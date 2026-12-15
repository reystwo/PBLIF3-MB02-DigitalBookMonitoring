<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Relations\Pivot;

/**
 * Baris pivot catatan skors <-> jenis pelanggaran, dengan poin yang tercatat
 * saat catatan dibuat (tidak ikut berubah bila bobot master diubah kemudian).
 */
class StudentNoteViolation extends Pivot
{
    protected $table = 'student_note_violations';

    public $incrementing = true;

    public $timestamps = false;

    protected function casts(): array
    {
        return [
            'student_note_id' => 'integer',
            'violation_type_id' => 'integer',
            'points_recorded' => 'integer',
        ];
    }
}
