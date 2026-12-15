<?php

namespace App\Http\Resources;

use App\Models\Kelas;
use App\Models\Siswa;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * Detail kelas beserta URL gambar jadwal pelajaran ("ClassResource" pada spesifikasi).
 * Daftar siswa hanya ikut bila relasinya dimuat (khusus wali kelas).
 *
 * @mixin Kelas
 */
class KelasResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'id_kelas' => $this->id_kelas,
            'nama_kelas' => $this->nama_kelas,
            'tingkat' => $this->tingkat,
            'tahun_ajaran' => $this->tahun_ajaran,
            'wali_kelas' => $this->whenLoaded('waliGuru', fn () => $this->waliGuru?->user?->nama ?? ''),
            'total_siswa' => $this->whenCounted('siswa', fn ($jumlah) => (int) $jumlah),
            'schedule_image_url' => $this->scheduleImageUrl(),
            'can_update_schedule' => (bool) $request->user()?->can('updateSchedule', $this->resource),
            'siswa' => $this->whenLoaded('siswa', fn () => $this->siswa->map(fn (Siswa $s) => [
                'id_siswa' => $s->id_siswa,
                'nis' => $s->nis,
                'nama' => $s->nama,
                'perempuan' => $s->perempuan,
                'jumlah_catatan' => (int) ($s->catatan_penghubung_count ?? 0),
            ])->values()->all()),
        ];
    }
}
