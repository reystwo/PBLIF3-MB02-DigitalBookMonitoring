<?php

namespace Database\Seeders;

use App\Models\ViolationType;
use Illuminate\Database\Seeder;

/**
 * Daftar pelanggaran standar sekolah beserta poin skorsnya.
 * Aman dijalankan berulang (updateOrCreate berdasarkan nama), mis. pada database
 * yang sudah berisi data: php artisan db:seed --class=ViolationTypeSeeder
 */
class ViolationTypeSeeder extends Seeder
{
    public const DATA = [
        ['name' => 'Terlambat masuk kelas', 'score_points' => 5, 'description' => 'Datang setelah bel masuk atau setelah jam pelajaran dimulai.'],
        ['name' => 'Tidak mengerjakan tugas', 'score_points' => 5, 'description' => 'Tidak mengumpulkan PR atau tugas sesuai tenggat.'],
        ['name' => 'Atribut seragam tidak lengkap', 'score_points' => 5, 'description' => 'Tidak memakai dasi, ikat pinggang, atau atribut wajib lain.'],
        ['name' => 'Menggunakan HP saat pelajaran', 'score_points' => 10, 'description' => 'Memakai ponsel tanpa izin guru selama kegiatan belajar.'],
        ['name' => 'Membolos / meninggalkan kelas tanpa izin', 'score_points' => 15, 'description' => 'Tidak mengikuti pelajaran atau keluar kelas tanpa izin.'],
        ['name' => 'Berkata kasar / tidak sopan', 'score_points' => 15, 'description' => 'Mengucapkan kata kasar atau bersikap tidak sopan kepada guru/teman.'],
        ['name' => 'Berkelahi / mengganggu teman', 'score_points' => 25, 'description' => 'Terlibat perkelahian, perundungan, atau mengganggu teman.'],
        ['name' => 'Merusak fasilitas sekolah', 'score_points' => 30, 'description' => 'Mencoret, merusak, atau menghilangkan sarana milik sekolah.'],
    ];

    public function run(): void
    {
        foreach (self::DATA as $item) {
            ViolationType::updateOrCreate(
                ['name' => $item['name']],
                ['score_points' => $item['score_points'], 'description' => $item['description']],
            );
        }
    }
}
