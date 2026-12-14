<?php

namespace App\Policies;

use App\Models\Announcement;
use App\Models\User;
use Illuminate\Auth\Access\Response;

/**
 * Hak akses pengumuman (terdaftar otomatis untuk model Announcement).
 * - Guru: hanya pengumuman buatannya sendiri yang boleh dilihat, diubah, dan dihapus.
 * - Orang Tua: hanya pengumuman global atau kelas tempat anaknya terdaftar.
 */
class AnnouncementPolicy
{
    public const PESAN_BUKAN_MILIK = 'Akses ditolak. Pengumuman ini bukan milik Anda.';

    public const PESAN_TIDAK_RELEVAN = 'Akses ditolak. Pengumuman ini tidak ditujukan untuk kelas anak Anda.';

    public const PESAN_TANPA_PROFIL_GURU = 'Akun ini belum memiliki profil guru. Hubungi Administrator.';

    public function viewAny(User $user): bool
    {
        return in_array($user->role, ['guru', 'orang_tua'], true);
    }

    public function view(User $user, Announcement $announcement): Response
    {
        return match ($user->role) {
            'guru' => $this->milikGuru($user, $announcement),
            'orang_tua' => Announcement::query()
                ->whereKey($announcement->getKey())
                ->visibleToParent($user->orangTua)
                ->exists()
                    ? Response::allow()
                    : Response::deny(self::PESAN_TIDAK_RELEVAN),
            default => Response::deny('Akses ditolak untuk peran Anda.'),
        };
    }

    public function create(User $user): Response
    {
        return $user->role === 'guru' && $user->guru !== null
            ? Response::allow()
            : Response::deny(self::PESAN_TANPA_PROFIL_GURU);
    }

    public function update(User $user, Announcement $announcement): Response
    {
        return $this->milikGuru($user, $announcement);
    }

    public function delete(User $user, Announcement $announcement): Response
    {
        return $this->milikGuru($user, $announcement);
    }

    /**
     * Kepemilikan dicek dari profil guru akun yang login, bukan dari input request (cegah IDOR).
     */
    private function milikGuru(User $user, Announcement $announcement): Response
    {
        $idGuru = $user->role === 'guru' ? $user->guru?->id_guru : null;

        return $idGuru !== null && (int) $announcement->teacher_id === (int) $idGuru
            ? Response::allow()
            : Response::deny(self::PESAN_BUKAN_MILIK);
    }
}
