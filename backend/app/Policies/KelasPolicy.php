<?php

namespace App\Policies;

use App\Models\Kelas;
use App\Models\User;
use Illuminate\Auth\Access\Response;

/**
 * Hak akses data kelas & jadwal pelajaran (terdaftar otomatis untuk model Kelas).
 * - Guru: hanya kelas yang ia ampu sebagai wali kelas (kelas.id_wali_guru).
 * - Orang Tua: hanya kelas tempat anaknya terdaftar (baca saja).
 */
class KelasPolicy
{
    public const PESAN_BUKAN_WALI = 'Akses ditolak. Anda bukan wali kelas ini.';

    public const PESAN_BUKAN_KELAS_ANAK = 'Akses ditolak. Anak Anda tidak terdaftar di kelas ini.';

    public function view(User $user, Kelas $kelas): Response
    {
        return match ($user->role) {
            'guru' => $this->waliKelas($user, $kelas)
                ? Response::allow()
                : Response::deny(self::PESAN_BUKAN_WALI),
            'orang_tua' => $this->kelasAnak($user, $kelas)
                ? Response::allow()
                : Response::deny(self::PESAN_BUKAN_KELAS_ANAK),
            default => Response::deny('Akses ditolak untuk peran Anda.'),
        };
    }

    /**
     * Unggah/ganti gambar jadwal: hanya wali kelas tersebut.
     */
    public function updateSchedule(User $user, Kelas $kelas): Response
    {
        return $this->waliKelas($user, $kelas)
            ? Response::allow()
            : Response::deny("Akses ditolak. Hanya wali kelas {$kelas->nama_kelas} yang dapat mengubah jadwal pelajaran.");
    }

    /**
     * Dicek dari profil guru akun yang login, bukan dari input request (cegah IDOR).
     */
    private function waliKelas(User $user, Kelas $kelas): bool
    {
        $idGuru = $user->role === 'guru' ? $user->guru?->id_guru : null;

        return $idGuru !== null && (int) $kelas->id_wali_guru === (int) $idGuru;
    }

    private function kelasAnak(User $user, Kelas $kelas): bool
    {
        $orangTua = $user->role === 'orang_tua' ? $user->orangTua : null;

        return $orangTua !== null
            && $orangTua->siswa()->where('siswa.id_kelas', $kelas->id_kelas)->exists();
    }
}
