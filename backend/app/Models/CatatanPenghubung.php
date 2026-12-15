<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class CatatanPenghubung extends Model
{
    use HasFactory;

    protected $table = 'catatan_penghubung';
    protected $primaryKey = 'id_catatan';

    /** Batas panjang isi catatan (selaras dengan batas karakter di form Flutter). */
    public const MAKS_ISI = 500;

    /** Kategori yang tersedia di form catatan; 'Umum' adalah nilai bawaan tabel. */
    public const KATEGORI = ['Akademik', 'Perilaku', 'Kesehatan', 'Kegiatan', 'Lainnya', 'Umum'];

    /** Kategori yang wajib memiliki sub-kategori perilaku (behavior_type). */
    public const KATEGORI_PERILAKU = 'Perilaku';

    public const PERILAKU_BAIK = 'baik';

    public const PERILAKU_SKORS = 'skors';

    public const JENIS_PERILAKU = [self::PERILAKU_BAIK, self::PERILAKU_SKORS];

    /** Batas jumlah pelanggaran dalam satu catatan skors. */
    public const MAKS_PELANGGARAN = 20;

    protected $fillable = [
        'parent_id',
        'id_siswa',
        'id_pengirim',
        'id_penerima',
        'isi_catatan',
        'tanggal',
        'status_dibaca',
        'kategori',
        'behavior_type',
        'total_score',
        'lampiran_nama',
        'lampiran_ukuran',
    ];

    protected function casts(): array
    {
        return [
            'id_catatan' => 'integer',
            'parent_id' => 'integer',
            'id_siswa' => 'integer',
            'id_pengirim' => 'integer',
            'id_penerima' => 'integer',
            'total_score' => 'integer',
            'tanggal' => 'datetime',
            'created_at' => 'datetime',
            'updated_at' => 'datetime',
        ];
    }

    /**
     * Pelanggaran yang dicatat pada catatan skors, urut sesuai saat dipilih.
     * Poin diambil dari pivot points_recorded (nilai saat catatan dibuat).
     */
    public function violations()
    {
        return $this->belongsToMany(
            ViolationType::class,
            'student_note_violations',
            'student_note_id',
            'violation_type_id',
        )->using(StudentNoteViolation::class)
            ->withPivot('id', 'points_recorded')
            ->orderBy('student_note_violations.id');
    }

    /**
     * Catatan yang boleh dibaca seorang Guru: catatan yang ia kirim/terima,
     * atau catatan siswa di kelas yang ia ampu sebagai wali kelas.
     */
    public function scopeDapatDiaksesGuru(Builder $query, User $user): Builder
    {
        return $query->where(function ($q) use ($user) {
            $q->where('id_pengirim', $user->id_user)
                ->orWhere('id_penerima', $user->id_user)
                ->orWhereHas('siswa', fn ($sq) => $sq->tanggungJawabGuru($user->guru));
        });
    }

    /**
     * Catatan induk jika record ini merupakan balasan dalam thread.
     */
    public function induk()
    {
        return $this->belongsTo(self::class, 'parent_id', 'id_catatan');
    }

    /**
     * Daftar balasan di bawah catatan induk ini, berurutan kronologis (terlama ke terbaru).
     */
    public function balasan()
    {
        return $this->hasMany(self::class, 'parent_id', 'id_catatan')
            ->orderBy('tanggal', 'ASC')
            ->orderBy('id_catatan', 'ASC');
    }

    /**
     * Siswa yang dibahas dalam catatan
     */
    public function siswa()
    {
        return $this->belongsTo(Siswa::class, 'id_siswa', 'id_siswa');
    }

    /**
     * Pengirim catatan (Guru atau Orang Tua)
     */
    public function pengirim()
    {
        return $this->belongsTo(User::class, 'id_pengirim', 'id_user');
    }

    /**
     * Penerima catatan (Orang Tua atau Guru)
     */
    public function penerima()
    {
        return $this->belongsTo(User::class, 'id_penerima', 'id_user');
    }
}
