<?php

namespace App\Http\Resources;

use App\Models\Announcement;
use App\Models\AnnouncementRead;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Support\Facades\URL;

/**
 * Format JSON pengumuman untuk aplikasi Flutter.
 * Field kondisional:
 * - is_read, read_at      : hanya untuk Orang Tua
 * - read_count, recipient_count : hanya untuk Guru pembuat
 * - readers               : hanya pada detail untuk Guru pembuat
 *
 * @mixin Announcement
 */
class AnnouncementResource extends JsonResource
{
    /** Masa berlaku URL lampiran bertanda tangan. */
    public const MENIT_URL_LAMPIRAN = 30;

    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'title' => $this->title,
            'content' => $this->content,
            'priority' => $this->priority,
            'is_important' => $this->isImportant(),
            'class_id' => $this->class_id,
            'class_name' => $this->kelas?->nama_kelas,
            'target_label' => $this->targetLabel(),
            'teacher' => [
                'id' => $this->teacher_id,
                'name' => $this->teacher?->user?->nama ?? '',
            ],
            'attachment' => $this->lampiran(),
            'published_at' => $this->published_at?->toIso8601String(),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
            'is_read' => $this->whenHas('is_read', fn ($nilai) => (bool) $nilai),
            'read_at' => $this->whenHas('read_at'),
            'read_count' => $this->whenCounted('reads'),
            'recipient_count' => $this->whenHas('recipient_count', fn ($nilai) => (int) $nilai),
            'readers' => $this->whenLoaded('reads', fn () => $this->reads->map(fn (AnnouncementRead $r) => [
                'parent_id' => $r->parent_id,
                'name' => $r->orangTua?->user?->nama ?? 'Orang Tua',
                'read_at' => $r->read_at?->toIso8601String(),
            ])->values()),
        ];
    }

    /**
     * Lampiran disajikan lewat URL bertanda tangan berjangka. URL ini hanya ikut
     * dalam respons untuk pengguna yang lolos Policy, sehingga file tidak bisa
     * dibuka dengan menebak id pengumuman.
     */
    private function lampiran(): ?array
    {
        if (! $this->hasAttachment()) {
            return null;
        }

        $kedaluwarsa = now()->addMinutes(self::MENIT_URL_LAMPIRAN);
        $url = fn (array $tambahan = []) => URL::temporarySignedRoute(
            'pengumuman.lampiran',
            $kedaluwarsa,
            ['announcement' => $this->id, ...$tambahan],
        );

        return [
            'name' => $this->attachment_name ?: basename($this->attachment_path),
            'size' => $this->attachment_size,
            'type' => $this->attachmentType(),
            'url' => $url(),
            'download_url' => $url(['download' => 1]),
            'expires_at' => $kedaluwarsa->toIso8601String(),
        ];
    }
}
