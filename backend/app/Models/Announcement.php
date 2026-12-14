<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Query\Builder as QueryBuilder;
use Illuminate\Support\Facades\Storage;

/**
 * Pengumuman dari Guru. class_id NULL = pengumuman global untuk semua kelas.
 */
class Announcement extends Model
{
    protected $table = 'announcements';

    public const PRIORITY_NORMAL = 'normal';

    public const PRIORITY_IMPORTANT = 'important';

    public const PRIORITIES = [self::PRIORITY_NORMAL, self::PRIORITY_IMPORTANT];

    /** Batas panjang (selaras dengan form Flutter). */
    public const MAKS_JUDUL = 150;

    public const MAKS_ISI = 5000;

    /** Lampiran disimpan di disk privat dan hanya dibuka lewat URL bertanda tangan. */
    public const DISK = 'local';

    public const FOLDER_LAMPIRAN = 'announcements';

    public const MAKS_LAMPIRAN_KB = 5120;

    public const EKSTENSI_LAMPIRAN = ['jpg', 'jpeg', 'png', 'pdf'];

    protected $fillable = [
        'teacher_id',
        'class_id',
        'title',
        'content',
        'priority',
        'attachment_path',
        'attachment_name',
        'attachment_size',
        'published_at',
    ];

    protected function casts(): array
    {
        return [
            'teacher_id' => 'integer',
            'class_id' => 'integer',
            'attachment_size' => 'integer',
            'published_at' => 'datetime',
            'created_at' => 'datetime',
            'updated_at' => 'datetime',
        ];
    }

    // ==================== RELASI ====================

    /**
     * Guru pembuat pengumuman.
     */
    public function teacher(): BelongsTo
    {
        return $this->belongsTo(Guru::class, 'teacher_id', 'id_guru');
    }

    /**
     * Kelas tujuan (null = semua kelas).
     */
    public function kelas(): BelongsTo
    {
        return $this->belongsTo(Kelas::class, 'class_id', 'id_kelas');
    }

    public function reads(): HasMany
    {
        return $this->hasMany(AnnouncementRead::class);
    }

    // ==================== SCOPE ====================

    /**
     * Hanya pengumuman yang sudah terbit.
     */
    public function scopePublished(Builder $query): Builder
    {
        return $query->whereNotNull('published_at')->where('published_at', '<=', now());
    }

    /**
     * Pengumuman yang relevan bagi orang tua: global + kelas tempat anak-anaknya terdaftar.
     * Kelas anak dibaca langsung dari database (subquery), bukan dari input aplikasi,
     * sehingga orang tua tidak bisa melihat pengumuman kelas lain.
     */
    public function scopeVisibleToParent(Builder $query, ?OrangTua $orangTua): Builder
    {
        $idOrangTua = $orangTua?->id_orang_tua;

        return $query->published()->where(function (Builder $q) use ($idOrangTua) {
            $q->whereNull('class_id');

            if ($idOrangTua) {
                $q->orWhereIn('class_id', function (QueryBuilder $sub) use ($idOrangTua) {
                    $sub->select('siswa.id_kelas')
                        ->from('siswa')
                        ->join('siswa_orang_tua', 'siswa_orang_tua.id_siswa', '=', 'siswa.id_siswa')
                        ->where('siswa_orang_tua.id_orang_tua', $idOrangTua)
                        ->whereNotNull('siswa.id_kelas');
                });
            }
        });
    }

    /**
     * Penting lebih dulu, lalu yang terbaru.
     */
    public function scopeOrderForDisplay(Builder $query): Builder
    {
        return $query
            ->orderByRaw('CASE WHEN priority = ? THEN 0 ELSE 1 END', [self::PRIORITY_IMPORTANT])
            ->orderByDesc('published_at')
            ->orderByDesc('id');
    }

    // ==================== HELPER ====================

    public function isImportant(): bool
    {
        return $this->priority === self::PRIORITY_IMPORTANT;
    }

    public function hasAttachment(): bool
    {
        return ! empty($this->attachment_path);
    }

    /**
     * Jenis lampiran untuk aplikasi: 'image' (pratinjau) atau 'pdf' (unduh).
     */
    public function attachmentType(): ?string
    {
        if (! $this->hasAttachment()) {
            return null;
        }

        $ekstensi = strtolower(pathinfo($this->attachment_path, PATHINFO_EXTENSION));

        return match ($ekstensi) {
            'jpg', 'jpeg', 'png' => 'image',
            'pdf' => 'pdf',
            default => 'file',
        };
    }

    public function targetLabel(): string
    {
        if ($this->class_id === null) {
            return 'Semua Kelas';
        }

        $nama = $this->kelas?->nama_kelas;

        return $nama ? "Kelas {$nama}" : 'Kelas tidak ditemukan';
    }

    /**
     * Hapus file lampiran dari storage (path kosong/duplikat diabaikan).
     *
     * @param  iterable<string|null>  $paths
     */
    public static function hapusFileLampiran(iterable $paths): void
    {
        $paths = collect($paths)->filter()->unique()->values()->all();

        if ($paths !== []) {
            Storage::disk(self::DISK)->delete($paths);
        }
    }
}
