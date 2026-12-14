<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

/**
 * Catatan bahwa seorang orang tua sudah membuka sebuah pengumuman.
 */
class AnnouncementRead extends Model
{
    protected $table = 'announcement_reads';

    public $timestamps = false;

    protected $fillable = [
        'announcement_id',
        'parent_id',
        'read_at',
    ];

    protected function casts(): array
    {
        return [
            'announcement_id' => 'integer',
            'parent_id' => 'integer',
            'read_at' => 'datetime',
        ];
    }

    public function announcement(): BelongsTo
    {
        return $this->belongsTo(Announcement::class);
    }

    /**
     * Profil orang tua yang membaca.
     */
    public function orangTua(): BelongsTo
    {
        return $this->belongsTo(OrangTua::class, 'parent_id', 'id_orang_tua');
    }
}
