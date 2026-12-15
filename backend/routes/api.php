<?php

use App\Http\Controllers\Api\Admin\GuruController as AdminGuruController;
use App\Http\Controllers\Api\Admin\KelasController as AdminKelasController;
use App\Http\Controllers\Api\Admin\OrangTuaController as AdminOrangTuaController;
use App\Http\Controllers\Api\Admin\SiswaController as AdminSiswaController;
use App\Http\Controllers\Api\Guru\CatatanSiswaController as GuruCatatanSiswaController;
use App\Http\Controllers\Api\Guru\SiswaController as GuruSiswaController;
use App\Http\Controllers\Api\OrangTua\AnakController as OrangTuaAnakController;
use App\Http\Controllers\Api\AnnouncementController;
use App\Http\Controllers\Api\AuthController;
use App\Http\Controllers\Api\CatatanController;
use App\Http\Controllers\Api\DashboardController;
use App\Http\Controllers\Api\KelasController;
use App\Http\Controllers\Api\SiswaController;
use App\Http\Controllers\Api\ViolationTypeController;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| API Routes - Digital Book Connect
|--------------------------------------------------------------------------
*/

// Health Check
Route::get('/health', function () {
    return response()->json([
        'status' => 'ok',
        'service' => 'Digital Book Connect API',
        'timestamp' => now()->toIso8601String(),
    ]);
});

// Autentikasi Publik
Route::post('/login', [AuthController::class, 'login']);

$pengumumanTidakDitemukan = fn () => response()->json([
    'success' => false,
    'message' => 'Pengumuman tidak ditemukan.',
], 404);

// Lampiran pengumuman lewat URL bertanda tangan berjangka (tanpa Bearer Token), agar
// gambar dapat dimuat Image.network dan PDF dapat dibuka di browser. URL-nya hanya
// diberikan API kepada pengguna yang lolos AnnouncementPolicy.
Route::get('/pengumuman/{announcement}/lampiran', [AnnouncementController::class, 'lampiran'])
    ->whereNumber('announcement')
    ->middleware('signed')
    ->name('pengumuman.lampiran')
    ->missing($pengumumanTidakDitemukan);

$kelasTidakDitemukan = fn () => response()->json([
    'success' => false,
    'message' => 'Data kelas tidak ditemukan.',
], 404);

// Gambar jadwal pelajaran kelas (tanpa Bearer Token agar dapat dimuat Image.network).
// Nama file acak hasil unggahan wajib cocok, sehingga URL tidak dapat ditebak.
Route::get('/classes/{kelas}/schedule-image/{filename}', [KelasController::class, 'gambarJadwal'])
    ->whereNumber('kelas')
    ->where('filename', '[A-Za-z0-9]{1,100}\.(jpg|jpeg|png)')
    ->name('classes.schedule-image.show')
    ->missing($kelasTidakDitemukan);

// Rute Terproteksi (Bearer Token Sanctum)
Route::middleware('auth:sanctum')->group(function () use ($pengumumanTidakDitemukan, $kelasTidakDitemukan) {
    // Profil & Sesi
    Route::get('/me', [AuthController::class, 'me']);
    Route::get('/user', [AuthController::class, 'me']);
    Route::post('/logout', [AuthController::class, 'logout']);

    // Dashboard & Notifikasi
    Route::get('/dashboard', [DashboardController::class, 'index']);
    Route::get('/notifikasi', [DashboardController::class, 'notifikasi']);

    // Kelas & Siswa
    Route::get('/kelas', [SiswaController::class, 'kelasList']);
    Route::get('/siswa', [SiswaController::class, 'index']);

    // Detail kelas + jadwal pelajaran berbasis gambar. Cakupan dicek KelasPolicy:
    // wali kelas (lihat & ganti jadwal), orang tua siswa di kelas tsb (lihat saja).
    Route::prefix('classes')->name('classes.')->group(function () use ($kelasTidakDitemukan) {
        Route::get('{kelas}', [KelasController::class, 'show'])
            ->middleware('role:guru,orang_tua')
            ->whereNumber('kelas')->name('show')->missing($kelasTidakDitemukan);
        Route::post('{kelas}/schedule-image', [KelasController::class, 'unggahJadwal'])
            ->middleware('role:guru')
            ->whereNumber('kelas')->name('schedule-image.store')->missing($kelasTidakDitemukan);
    });

    // Master jenis pelanggaran (form catatan Perilaku -> Skors)
    Route::get('/violation-types', [ViolationTypeController::class, 'index'])->name('violation-types.index');

    // Catatan Penghubung
    Route::get('/catatan', [CatatanController::class, 'index']);
    Route::get('/catatan/{id}', [CatatanController::class, 'show']);
    Route::post('/catatan', [CatatanController::class, 'store']);
    Route::post('/catatan/{id}/balas', [CatatanController::class, 'reply']);
    Route::patch('/catatan/{id}/baca', [CatatanController::class, 'markAsRead']);

    // Siswa tanggung jawab Guru (wali kelas) beserta riwayat & tambah catatan
    Route::middleware('role:guru')->prefix('guru')->name('guru.')->group(function () {
        $siswaTidakDitemukan = fn () => response()->json([
            'success' => false,
            'message' => 'Data siswa tidak ditemukan.',
        ], 404);

        Route::get('siswa', [GuruSiswaController::class, 'index'])->name('siswa.index');
        Route::get('siswa/{siswa}', [GuruSiswaController::class, 'show'])
            ->whereNumber('siswa')->name('siswa.show')->missing($siswaTidakDitemukan);
        Route::get('siswa/{siswa}/catatan', [GuruCatatanSiswaController::class, 'index'])
            ->whereNumber('siswa')->name('siswa.catatan.index')->missing($siswaTidakDitemukan);
        Route::post('siswa/{siswa}/catatan', [GuruCatatanSiswaController::class, 'store'])
            ->whereNumber('siswa')->name('siswa.catatan.store')->missing($siswaTidakDitemukan);
    });

    // Pengumuman: Guru & Orang Tua membaca (cakupan dibedakan di controller + Policy),
    // hanya Guru yang boleh membuat/mengubah/menghapus (pemilik dicek oleh Policy).
    Route::prefix('pengumuman')->name('pengumuman.')->group(function () use ($pengumumanTidakDitemukan) {
        Route::middleware('role:guru,orang_tua')->group(function () use ($pengumumanTidakDitemukan) {
            Route::get('/', [AnnouncementController::class, 'index'])->name('index');
            Route::get('{announcement}', [AnnouncementController::class, 'show'])
                ->whereNumber('announcement')->name('show')->missing($pengumumanTidakDitemukan);
        });

        Route::middleware('role:guru')->group(function () use ($pengumumanTidakDitemukan) {
            Route::get('kelas', [AnnouncementController::class, 'kelasTujuan'])->name('kelas');
            Route::post('/', [AnnouncementController::class, 'store'])->name('store');
            // Multipart dari Flutter dikirim sebagai POST + _method=PUT
            Route::match(['put', 'patch'], '{announcement}', [AnnouncementController::class, 'update'])
                ->whereNumber('announcement')->name('update')->missing($pengumumanTidakDitemukan);
            Route::delete('{announcement}', [AnnouncementController::class, 'destroy'])
                ->whereNumber('announcement')->name('destroy')->missing($pengumumanTidakDitemukan);
        });
    });

    // Anak (siswa) yang ditautkan pada akun Orang Tua / Wali yang sedang login
    Route::middleware('role:orang_tua')->prefix('orang-tua')->name('orang_tua.')->group(function () {
        Route::get('anak', [OrangTuaAnakController::class, 'index'])->name('anak.index');
    });

    // Kelola Data (khusus Admin) - seluruh operasi baca/tambah/ubah/hapus
    Route::middleware('role:admin')->prefix('admin')->name('admin.')->group(function () {
        $tidakDitemukan = fn (string $label) => fn () => response()->json([
            'success' => false,
            'message' => "Data {$label} tidak ditemukan.",
        ], 404);

        Route::apiResource('guru', AdminGuruController::class)
            ->parameters(['guru' => 'guru'])
            ->missing($tidakDitemukan('guru'));

        Route::apiResource('orang-tua', AdminOrangTuaController::class)
            ->parameters(['orang-tua' => 'orangTua'])
            ->missing($tidakDitemukan('orang tua'));

        Route::apiResource('siswa', AdminSiswaController::class)
            ->parameters(['siswa' => 'siswa'])
            ->missing($tidakDitemukan('siswa'));

        Route::apiResource('kelas', AdminKelasController::class)
            ->parameters(['kelas' => 'kelas'])
            ->missing($tidakDitemukan('kelas'));

        // Keluarkan siswa dari kelas (hanya melepas relasi siswa.id_kelas, data siswa tetap ada)
        Route::delete('kelas/{kelas}/siswa/{siswa}', [AdminKelasController::class, 'keluarkanSiswa'])
            ->whereNumber(['kelas', 'siswa'])
            ->name('kelas.siswa.destroy')
            ->missing($tidakDitemukan('kelas atau siswa'));
    });
});
