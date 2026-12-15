<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Facades\Storage;

class Kelas extends Model
{
    use HasFactory;

    /** Disk & folder gambar jadwal pelajaran (storage/app/public/schedules). */
    public const DISK_JADWAL = 'public';

    public const FOLDER_JADWAL = 'schedules';

    public const MAKS_JADWAL_KB = 5120;

    public const EKSTENSI_JADWAL = ['jpg', 'jpeg', 'png'];

    protected $table = 'kelas';
    protected $primaryKey = 'id_kelas';
    public $timestamps = false;

    // schedule_image_path sengaja tidak fillable: hanya diubah lewat endpoint unggah jadwal
    protected $fillable = [
        'nama_kelas',
        'tingkat',
        'tahun_ajaran',
        'id_wali_guru',
    ];

    /**
     * URL publik gambar jadwal, atau null bila belum diunggah. Disajikan lewat rute API
     * (bukan /storage langsung) agar ikut aturan CORS untuk Flutter Web, tidak bergantung
     * pada `php artisan storage:link`, dan memakai host yang dipakai aplikasi saat request.
     * Nama file acak dari store() ikut di URL sehingga URL berubah setiap jadwal diganti.
     */
    public function scheduleImageUrl(): ?string
    {
        if (empty($this->schedule_image_path)) {
            return null;
        }

        return route('classes.schedule-image.show', [
            'kelas' => $this->id_kelas,
            'filename' => basename($this->schedule_image_path),
        ]);
    }

    /**
     * Hapus file gambar jadwal dari disk (dipanggil setelah perubahan data berhasil).
     *
     * @param  iterable<string|null>  $paths
     */
    public static function hapusFileJadwal(iterable $paths): void
    {
        $daftar = array_values(array_filter(
            is_array($paths) ? $paths : iterator_to_array($paths, false),
            fn ($path) => is_string($path) && $path !== '',
        ));

        if ($daftar !== []) {
            Storage::disk(self::DISK_JADWAL)->delete($daftar);
        }
    }

    /**
     * Guru wali kelas
     */
    public function waliGuru()
    {
        return $this->belongsTo(Guru::class, 'id_wali_guru', 'id_guru');
    }

    /**
     * Siswa-siswa di kelas ini
     */
    public function siswa()
    {
        return $this->hasMany(Siswa::class, 'id_kelas', 'id_kelas');
    }

    /**
     * Pengumuman yang ditujukan khusus ke kelas ini
     */
    public function announcements()
    {
        return $this->hasMany(Announcement::class, 'class_id', 'id_kelas');
    }
}
