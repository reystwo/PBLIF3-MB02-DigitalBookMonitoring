<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;

/**
 * Master jenis pelanggaran beserta bobot poin skorsnya.
 */
class ViolationType extends Model
{
    use HasFactory;

    protected $table = 'violation_types';

    protected $fillable = [
        'name',
        'score_points',
        'description',
    ];

    protected function casts(): array
    {
        return [
            'score_points' => 'integer',
        ];
    }

    /**
     * Catatan skors yang mencatat pelanggaran ini.
     */
    public function catatan(): BelongsToMany
    {
        return $this->belongsToMany(
            CatatanPenghubung::class,
            'student_note_violations',
            'violation_type_id',
            'student_note_id',
        )->using(StudentNoteViolation::class)->withPivot('points_recorded');
    }
}
