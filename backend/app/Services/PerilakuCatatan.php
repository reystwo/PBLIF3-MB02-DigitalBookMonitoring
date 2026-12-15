<?php

namespace App\Services;

use App\Models\CatatanPenghubung;
use App\Models\ViolationType;
use Illuminate\Support\Collection;
use Illuminate\Validation\Rule;

/**
 * Aturan & penyimpanan sub-kategori perilaku catatan ("Baik" / "Skors").
 * Dipakai oleh setiap endpoint yang membuat catatan agar aturannya seragam:
 * - kategori Perilaku wajib memilih behavior_type (baik / skors);
 * - behavior_type skors wajib memilih minimal 1 pelanggaran (violation_ids);
 * - total_score selalu dihitung server dari poin master, tidak pernah dari input.
 */
final class PerilakuCatatan
{
    /**
     * @param  Collection<int, ViolationType>  $pelanggaran
     */
    private function __construct(
        public readonly ?string $jenis,
        public readonly Collection $pelanggaran,
    ) {}

    /**
     * Aturan validasi; field `kategori` harus ikut divalidasi pada request yang sama.
     */
    public static function rules(): array
    {
        $perilaku = CatatanPenghubung::KATEGORI_PERILAKU;
        $skors = CatatanPenghubung::PERILAKU_SKORS;

        return [
            'behavior_type' => [
                'nullable',
                "required_if:kategori,{$perilaku}",
                "prohibited_unless:kategori,{$perilaku}",
                Rule::in(CatatanPenghubung::JENIS_PERILAKU),
            ],
            'violation_ids' => [
                'nullable',
                "required_if:behavior_type,{$skors}",
                "prohibited_unless:behavior_type,{$skors}",
                'array',
                'min:1',
                'max:'.CatatanPenghubung::MAKS_PELANGGARAN,
            ],
            'violation_ids.*' => ['integer', 'distinct', Rule::exists('violation_types', 'id')],
        ];
    }

    public static function messages(): array
    {
        return [
            'behavior_type.required_if' => 'Pilih sub-kategori perilaku: Baik atau Skors.',
            'behavior_type.prohibited_unless' => 'Sub-kategori perilaku hanya boleh diisi untuk kategori Perilaku.',
            'behavior_type.in' => 'Sub-kategori perilaku harus Baik atau Skors.',
            'violation_ids.required_if' => 'Pilih minimal satu pelanggaran untuk catatan Skors.',
            'violation_ids.min' => 'Pilih minimal satu pelanggaran untuk catatan Skors.',
            'violation_ids.prohibited_unless' => 'Daftar pelanggaran hanya boleh diisi untuk perilaku Skors.',
            'violation_ids.array' => 'Daftar pelanggaran tidak valid.',
            'violation_ids.max' => 'Maksimal :max pelanggaran dalam satu catatan.',
            'violation_ids.*.integer' => 'Jenis pelanggaran yang dipilih tidak valid.',
            'violation_ids.*.exists' => 'Jenis pelanggaran yang dipilih tidak valid.',
            'violation_ids.*.distinct' => 'Pelanggaran yang sama tidak boleh dipilih dua kali.',
        ];
    }

    /**
     * Bentuk data perilaku dari input yang SUDAH lolos validasi rules().
     */
    public static function dariInput(array $data): self
    {
        if (($data['kategori'] ?? null) !== CatatanPenghubung::KATEGORI_PERILAKU) {
            return new self(null, collect());
        }

        $jenis = $data['behavior_type'] ?? null;
        if ($jenis !== CatatanPenghubung::PERILAKU_SKORS) {
            return new self($jenis, collect());
        }

        $ids = array_map('intval', $data['violation_ids'] ?? []);
        $urutan = array_flip($ids);

        $pelanggaran = ViolationType::query()
            ->whereIn('id', $ids)
            ->get()
            ->sortBy(fn (ViolationType $v) => $urutan[$v->id] ?? PHP_INT_MAX)
            ->values();

        return new self($jenis, $pelanggaran);
    }

    public function totalPoin(): int
    {
        return (int) $this->pelanggaran->sum('score_points');
    }

    /**
     * Kolom yang ikut disimpan pada catatan_penghubung.
     *
     * @return array{behavior_type: ?string, total_score: int}
     */
    public function atribut(): array
    {
        return [
            'behavior_type' => $this->jenis,
            'total_score' => $this->totalPoin(),
        ];
    }

    /**
     * Simpan rincian pelanggaran beserta poin saat ini ke student_note_violations.
     * Panggil di dalam transaksi yang sama dengan pembuatan catatan.
     */
    public function lampirkanKe(CatatanPenghubung $catatan): void
    {
        foreach ($this->pelanggaran as $pelanggaran) {
            $catatan->violations()->attach($pelanggaran->id, [
                'points_recorded' => $pelanggaran->score_points,
            ]);
        }
    }
}
