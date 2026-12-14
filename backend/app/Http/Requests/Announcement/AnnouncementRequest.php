<?php

namespace App\Http\Requests\Announcement;

use App\Models\Announcement;
use Illuminate\Auth\Access\Response;
use Illuminate\Contracts\Validation\Validator;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Http\Exceptions\HttpResponseException;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;

/**
 * Dasar validasi & otorisasi tambah/ubah pengumuman oleh Guru.
 * Guru pembuat selalu diambil dari akun login; field seperti teacher_id
 * di body tidak pernah dibaca.
 */
abstract class AnnouncementRequest extends FormRequest
{
    private ?Response $hasilOtorisasi = null;

    /**
     * Ability Policy yang dicek beserta targetnya (kelas model atau instance).
     *
     * @return array{0: string, 1: Announcement|class-string<Announcement>}
     */
    abstract protected function abilityPolicy(): array;

    public function authorize(): bool
    {
        [$ability, $target] = $this->abilityPolicy();
        $this->hasilOtorisasi = Gate::forUser($this->user())->inspect($ability, $target);

        return $this->hasilOtorisasi->allowed();
    }

    /**
     * Rapikan teks (termasuk spasi unicode) agar isian berisi spasi saja ditolak.
     */
    protected function prepareForValidation(): void
    {
        foreach (['title', 'content'] as $field) {
            $nilai = $this->input($field);
            if (is_string($nilai)) {
                $this->merge([$field => Str::trim($nilai)]);
            }
        }
    }

    /**
     * Kelas tujuan hanya boleh kelas yang diampu guru login (null = semua kelas).
     */
    protected function aturanKelas(): array
    {
        $idGuru = $this->user()?->guru?->id_guru ?? 0;

        return ['nullable', 'integer', Rule::exists('kelas', 'id_kelas')->where('id_wali_guru', $idGuru)];
    }

    protected function aturanLampiran(): array
    {
        return [
            'nullable',
            'file',
            'mimes:'.implode(',', Announcement::EKSTENSI_LAMPIRAN),
            'max:'.Announcement::MAKS_LAMPIRAN_KB,
        ];
    }

    public function messages(): array
    {
        return [
            'title.required' => 'Judul pengumuman wajib diisi.',
            'title.string' => 'Judul pengumuman harus berupa teks.',
            'title.max' => 'Judul pengumuman maksimal :max karakter.',
            'content.required' => 'Isi pengumuman wajib diisi.',
            'content.string' => 'Isi pengumuman harus berupa teks.',
            'content.max' => 'Isi pengumuman maksimal :max karakter.',
            'class_id.integer' => 'Kelas tujuan tidak valid.',
            'class_id.exists' => 'Kelas tujuan tidak valid atau bukan kelas yang Anda ampu.',
            'priority.in' => 'Prioritas harus normal atau important.',
            'attachment.file' => 'Lampiran harus berupa file.',
            'attachment.uploaded' => 'Lampiran gagal diunggah. Pastikan ukurannya tidak lebih dari 5 MB.',
            'attachment.mimes' => 'Lampiran harus berupa gambar JPG/PNG atau dokumen PDF.',
            'attachment.max' => 'Ukuran lampiran maksimal 5 MB.',
            'remove_attachment.boolean' => 'Nilai hapus lampiran tidak valid.',
        ];
    }

    protected function failedValidation(Validator $validator): void
    {
        throw new HttpResponseException(response()->json([
            'success' => false,
            'message' => $validator->errors()->first(),
            'errors' => $validator->errors()->toArray(),
        ], 422));
    }

    protected function failedAuthorization(): void
    {
        throw new HttpResponseException(response()->json([
            'success' => false,
            'message' => $this->hasilOtorisasi?->message() ?: 'Akses ditolak.',
        ], 403));
    }
}
