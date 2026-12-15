<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\Kelas\UnggahJadwalRequest;
use App\Http\Resources\KelasResource;
use App\Models\Kelas;
use App\Models\User;
use Illuminate\Http\Exceptions\HttpResponseException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Facades\Storage;
use Symfony\Component\HttpFoundation\StreamedResponse;
use Throwable;

/**
 * Detail kelas & jadwal pelajaran berbasis gambar.
 * - GET  /api/classes/{kelas}                          : wali kelas & orang tua siswa di kelas itu
 * - POST /api/classes/{kelas}/schedule-image           : unggah/ganti jadwal (wali kelas)
 * - GET  /api/classes/{kelas}/schedule-image/{file}    : file gambar (publik, nama file acak)
 */
class KelasController extends Controller
{
    public function show(Request $request, Kelas $kelas): JsonResponse
    {
        $user = $request->user();
        $this->otorisasi($user, 'view', $kelas);

        $kelas->load('waliGuru.user')->loadCount('siswa');

        // Daftar siswa hanya untuk wali kelas: orang tua tidak boleh melihat data teman sekelas anaknya
        if ($user->role === 'guru') {
            $kelas->load(['siswa' => fn ($q) => $q->withCount('catatanPenghubung')->orderBy('nama')->orderBy('id_siswa')]);
        }

        return $this->respons($request, $kelas, 'Detail kelas berhasil dimuat');
    }

    /**
     * Simpan gambar baru dulu, lalu ganti path di database (baris dikunci agar dua unggahan
     * bersamaan tidak meninggalkan file yatim). File lama dihapus hanya setelah berhasil.
     */
    public function unggahJadwal(UnggahJadwalRequest $request, Kelas $kelas): JsonResponse
    {
        $disk = Storage::disk(Kelas::DISK_JADWAL);
        $pathBaru = $request->file('schedule_image')->store(Kelas::FOLDER_JADWAL, Kelas::DISK_JADWAL);

        if (! is_string($pathBaru) || $pathBaru === '') {
            return response()->json([
                'success' => false,
                'message' => 'Gambar jadwal gagal disimpan di server. Silakan coba lagi.',
            ], 500);
        }

        try {
            $pathLama = DB::transaction(function () use ($kelas, $pathBaru) {
                $terkunci = Kelas::query()->whereKey($kelas->getKey())->lockForUpdate()->firstOrFail();
                $lama = $terkunci->schedule_image_path;
                $terkunci->forceFill(['schedule_image_path' => $pathBaru])->save();

                return $lama;
            });
        } catch (Throwable $e) {
            $disk->delete($pathBaru);

            throw $e;
        }

        if ($pathLama !== null && $pathLama !== $pathBaru) {
            Kelas::hapusFileJadwal([$pathLama]);
        }

        $kelas->refresh()->load('waliGuru.user')->loadCount('siswa');

        return $this->respons($request, $kelas, "Jadwal pelajaran kelas {$kelas->nama_kelas} berhasil diperbarui");
    }

    /**
     * Sajikan gambar jadwal. Tanpa token agar dapat dimuat Image.network; nama file acak
     * (40 karakter) wajib cocok dengan jadwal saat ini, sehingga URL tidak dapat ditebak
     * dan URL jadwal lama otomatis tidak berlaku setelah diganti.
     */
    public function gambarJadwal(Kelas $kelas, string $filename): StreamedResponse|JsonResponse
    {
        $path = $kelas->schedule_image_path;
        $disk = Storage::disk(Kelas::DISK_JADWAL);

        if (! is_string($path) || ! hash_equals(basename($path), $filename) || ! $disk->exists($path)) {
            return response()->json([
                'success' => false,
                'message' => 'Gambar jadwal pelajaran tidak ditemukan.',
            ], 404);
        }

        $ekstensi = pathinfo($path, PATHINFO_EXTENSION) ?: 'jpg';

        return $disk->response($path, "jadwal-pelajaran-kelas-{$kelas->id_kelas}.{$ekstensi}", [
            'Cache-Control' => 'public, max-age=86400',
            'X-Content-Type-Options' => 'nosniff',
        ]);
    }

    private function otorisasi(User $user, string $ability, Kelas $kelas): void
    {
        $hasil = Gate::forUser($user)->inspect($ability, $kelas);

        if ($hasil->denied()) {
            throw new HttpResponseException(response()->json([
                'success' => false,
                'message' => $hasil->message() ?: 'Akses ditolak.',
            ], 403));
        }
    }

    private function respons(Request $request, Kelas $kelas, string $message): JsonResponse
    {
        return response()->json([
            'success' => true,
            'message' => $message,
            'data' => (new KelasResource($kelas))->resolve($request),
        ], 200);
    }
}
