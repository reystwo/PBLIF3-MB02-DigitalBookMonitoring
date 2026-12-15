<?php

namespace App\Http\Requests\Kelas;

use App\Models\Kelas;
use Illuminate\Auth\Access\Response;
use Illuminate\Contracts\Validation\Validator;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Http\Exceptions\HttpResponseException;
use Illuminate\Support\Facades\Gate;

/**
 * Validasi & otorisasi unggah/ganti gambar jadwal pelajaran kelas.
 * Hanya wali kelas tersebut (KelasPolicy::updateSchedule); dicek sebelum validasi.
 */
class UnggahJadwalRequest extends FormRequest
{
    private ?Response $hasilOtorisasi = null;

    public function authorize(): bool
    {
        $kelas = $this->route('kelas');

        if (! $kelas instanceof Kelas) {
            return false;
        }

        $this->hasilOtorisasi = Gate::forUser($this->user())->inspect('updateSchedule', $kelas);

        return $this->hasilOtorisasi->allowed();
    }

    public function rules(): array
    {
        return [
            'schedule_image' => [
                'required',
                'file',
                'mimes:'.implode(',', Kelas::EKSTENSI_JADWAL),
                'max:'.Kelas::MAKS_JADWAL_KB,
            ],
        ];
    }

    public function messages(): array
    {
        return [
            'schedule_image.required' => 'Pilih gambar jadwal pelajaran terlebih dahulu.',
            'schedule_image.file' => 'Gambar jadwal harus berupa file.',
            'schedule_image.uploaded' => 'Gambar jadwal gagal diunggah. Pastikan ukurannya tidak lebih dari 5 MB.',
            'schedule_image.mimes' => 'Gambar jadwal harus berformat JPG atau PNG.',
            'schedule_image.max' => 'Ukuran gambar jadwal maksimal 5 MB.',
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
