<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Requests\Announcement\StoreAnnouncementRequest;
use App\Http\Requests\Announcement\UpdateAnnouncementRequest;
use App\Http\Resources\AnnouncementResource;
use App\Models\Announcement;
use App\Models\AnnouncementRead;
use App\Models\OrangTua;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Query\Builder as QueryBuilder;
use Illuminate\Http\Exceptions\HttpResponseException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Arr;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Symfony\Component\HttpFoundation\StreamedResponse;
use Throwable;

/**
 * Pengumuman Guru -> Orang Tua.
 * - Guru      : kelola (CRUD) pengumuman miliknya + statistik pembaca.
 * - Orang Tua : baca pengumuman global & kelas anaknya; membuka detail = tercatat dibaca.
 * Hak akses ditegakkan oleh AnnouncementPolicy, bukan oleh id dari aplikasi.
 */
class AnnouncementController extends Controller
{
    private const PER_PAGE_DEFAULT = 10;

    private const PER_PAGE_MAKS = 50;

    private const RELASI = ['kelas', 'teacher.user'];

    // ==================== DAFTAR ====================

    /**
     * Guru: pengumuman buatannya (+ jumlah pembaca).
     * Orang Tua: pengumuman global + kelas anaknya (+ flag is_read & unread_count).
     * Filter opsional: ?priority=important|normal, ?status=unread|read (Orang Tua).
     */
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        $this->otorisasi($user, 'viewAny', Announcement::class);

        return $user->role === 'guru'
            ? $this->daftarGuru($request)
            : $this->daftarOrangTua($request);
    }

    private function daftarGuru(Request $request): JsonResponse
    {
        $query = Announcement::with(self::RELASI)
            ->withCount('reads')
            ->where('teacher_id', $request->user()->guru?->id_guru ?? 0);

        $this->filterPrioritas($query, $request);

        $paginator = $query->orderForDisplay()->paginate($this->perPage($request));
        $this->isiJumlahPenerima($paginator->getCollection());

        return $this->responsDaftar($request, $paginator);
    }

    private function daftarOrangTua(Request $request): JsonResponse
    {
        $orangTua = $request->user()->orangTua;
        $dibacaOrangTuaIni = fn ($q) => $q->where('parent_id', $orangTua?->id_orang_tua ?? 0);

        $query = Announcement::with(self::RELASI)
            ->visibleToParent($orangTua)
            ->withExists(['reads as is_read' => $dibacaOrangTuaIni]);

        $this->filterPrioritas($query, $request);

        $status = $request->query('status');
        if ($status === 'unread') {
            $query->whereDoesntHave('reads', $dibacaOrangTuaIni);
        } elseif ($status === 'read') {
            $query->whereHas('reads', $dibacaOrangTuaIni);
        }

        $paginator = $query->orderForDisplay()->paginate($this->perPage($request));

        $belumDibaca = Announcement::query()
            ->visibleToParent($orangTua)
            ->whereDoesntHave('reads', $dibacaOrangTuaIni)
            ->count();

        return $this->responsDaftar($request, $paginator, ['unread_count' => $belumDibaca]);
    }

    // ==================== DETAIL ====================

    /**
     * Detail pengumuman. Bila dibuka Orang Tua, otomatis dicatat sebagai sudah dibaca.
     * Bila dibuka Guru pembuat, disertakan daftar orang tua yang sudah membaca.
     */
    public function show(Request $request, Announcement $announcement): JsonResponse
    {
        $user = $request->user();
        $this->otorisasi($user, 'view', $announcement);
        $announcement->load(self::RELASI);

        if ($user->role === 'orang_tua') {
            $this->catatDibaca($announcement, $user->orangTua);
        } else {
            $announcement->load(['reads' => fn ($q) => $q->with('orangTua.user')->orderByDesc('read_at')])
                ->loadCount('reads');
            $this->isiJumlahPenerima(collect([$announcement]));
        }

        return $this->responsSatu($request, $announcement, 'Detail pengumuman berhasil dimuat');
    }

    // ==================== KELOLA (GURU) ====================

    /**
     * Daftar kelas yang boleh dituju guru login (kelas yang ia ampu sebagai wali kelas).
     */
    public function kelasTujuan(Request $request): JsonResponse
    {
        $guru = $request->user()->guru;
        $kelas = $guru
            ? $guru->kelasWali()->orderBy('nama_kelas')->get(['id_kelas', 'nama_kelas', 'tahun_ajaran'])
            : collect();

        return response()->json([
            'success' => true,
            'message' => 'Daftar kelas tujuan berhasil dimuat',
            'data' => $kelas->map(fn ($k) => [
                'id_kelas' => $k->id_kelas,
                'nama_kelas' => $k->nama_kelas,
                'tahun_ajaran' => $k->tahun_ajaran,
            ])->values(),
        ], 200);
    }

    /**
     * Otorisasi (Policy: create) & validasi ada di StoreAnnouncementRequest.
     */
    public function store(StoreAnnouncementRequest $request): JsonResponse
    {
        $data = $request->validated();
        $lampiran = $this->simpanLampiran($request->file('attachment'));

        try {
            $announcement = Announcement::create([
                'teacher_id' => $request->user()->guru->id_guru,
                'class_id' => $data['class_id'] ?? null,
                'title' => $data['title'],
                'content' => $data['content'],
                'priority' => $data['priority'] ?? Announcement::PRIORITY_NORMAL,
                'published_at' => now(),
                ...$lampiran,
            ]);
        } catch (Throwable $e) {
            Announcement::hapusFileLampiran([$lampiran['attachment_path'] ?? null]);
            throw $e;
        }

        return $this->responsGuru($request, $announcement, 'Pengumuman berhasil dipublikasikan', 201);
    }

    /**
     * Otorisasi (Policy: update -> hanya pemilik) & validasi ada di UpdateAnnouncementRequest.
     * Lampiran: kirim 'attachment' untuk mengganti, atau remove_attachment=1 untuk menghapus.
     */
    public function update(UpdateAnnouncementRequest $request, Announcement $announcement): JsonResponse
    {
        $data = $request->validated();
        $atribut = Arr::only($data, ['title', 'content', 'class_id', 'priority']);
        $pathLama = $announcement->attachment_path;

        $lampiranBaru = $this->simpanLampiran($request->file('attachment'));
        if ($lampiranBaru !== []) {
            $atribut = [...$atribut, ...$lampiranBaru];
        } elseif ($request->boolean('remove_attachment')) {
            $atribut = [...$atribut, 'attachment_path' => null, 'attachment_name' => null, 'attachment_size' => null];
        }

        try {
            DB::transaction(function () use ($announcement, $atribut) {
                $announcement->update($atribut);

                // Target pindah ke kelas lain: tanda baca dari orang tua di luar kelas baru tidak relevan lagi
                if ($announcement->wasChanged('class_id') && $announcement->class_id !== null) {
                    $announcement->reads()
                        ->whereNotIn('parent_id', $this->subqueryOrangTuaKelas($announcement->class_id))
                        ->delete();
                }
            });
        } catch (Throwable $e) {
            Announcement::hapusFileLampiran([$lampiranBaru['attachment_path'] ?? null]);
            throw $e;
        }

        // File lama baru dihapus setelah data tersimpan, agar tidak hilang bila update gagal
        if ($pathLama && $pathLama !== $announcement->attachment_path) {
            Announcement::hapusFileLampiran([$pathLama]);
        }

        return $this->responsGuru($request, $announcement, 'Pengumuman berhasil diperbarui');
    }

    public function destroy(Request $request, Announcement $announcement): JsonResponse
    {
        $this->otorisasi($request->user(), 'delete', $announcement);

        $judul = $announcement->title;
        $path = $announcement->attachment_path;

        $announcement->delete();
        Announcement::hapusFileLampiran([$path]);

        return response()->json([
            'success' => true,
            'message' => "Pengumuman \"{$judul}\" berhasil dihapus",
        ], 200);
    }

    // ==================== LAMPIRAN ====================

    /**
     * Unduh/tampilkan lampiran. Route ini dilindungi middleware 'signed': URL-nya
     * hanya diberikan AnnouncementResource kepada pengguna yang lolos Policy.
     * ?download=1 (ikut ditandatangani) memaksa browser mengunduh file.
     */
    public function lampiran(Request $request, Announcement $announcement): StreamedResponse|JsonResponse
    {
        $disk = Storage::disk(Announcement::DISK);

        if (! $announcement->hasAttachment() || ! $disk->exists($announcement->attachment_path)) {
            return response()->json([
                'success' => false,
                'message' => 'Lampiran tidak ditemukan.',
            ], 404);
        }

        return $disk->response(
            $announcement->attachment_path,
            $announcement->attachment_name ?: basename($announcement->attachment_path),
            [
                'Cache-Control' => 'private, max-age=600',
                'X-Content-Type-Options' => 'nosniff',
            ],
            $request->boolean('download') ? 'attachment' : 'inline',
        );
    }

    // ==================== HELPER ====================

    /**
     * Jalankan Policy dan hentikan dengan 403 (format respons proyek) bila ditolak.
     */
    private function otorisasi(User $user, string $ability, Announcement|string $target): void
    {
        $hasil = Gate::forUser($user)->inspect($ability, $target);

        if ($hasil->denied()) {
            throw new HttpResponseException(response()->json([
                'success' => false,
                'message' => $hasil->message() ?: 'Akses ditolak.',
            ], 403));
        }
    }

    /**
     * firstOrCreate memakai createOrFirst + unique index, sehingga aman bila
     * detail dibuka bersamaan dari dua perangkat.
     */
    private function catatDibaca(Announcement $announcement, ?OrangTua $orangTua): void
    {
        if (! $orangTua) {
            $announcement->setAttribute('is_read', false);

            return;
        }

        $baca = AnnouncementRead::firstOrCreate(
            ['announcement_id' => $announcement->id, 'parent_id' => $orangTua->id_orang_tua],
            ['read_at' => now()],
        );

        $announcement->setAttribute('is_read', true);
        $announcement->setAttribute('read_at', $baca->read_at?->toIso8601String());
    }

    /**
     * Simpan file ke disk privat dengan nama acak (ekstensi ditebak dari isi file).
     *
     * @return array<string, mixed> atribut lampiran, atau [] bila tidak ada file
     */
    private function simpanLampiran(?UploadedFile $file): array
    {
        if (! $file) {
            return [];
        }

        $path = $file->store(Announcement::FOLDER_LAMPIRAN, Announcement::DISK);

        if ($path === false) {
            throw new HttpResponseException(response()->json([
                'success' => false,
                'message' => 'Lampiran gagal disimpan di server. Silakan coba lagi.',
            ], 500));
        }

        return [
            'attachment_path' => $path,
            'attachment_name' => Str::limit($file->getClientOriginalName(), 250, ''),
            'attachment_size' => $file->getSize(),
        ];
    }

    private function filterPrioritas(Builder $query, Request $request): void
    {
        $prioritas = $request->query('priority');

        if (is_string($prioritas) && in_array($prioritas, Announcement::PRIORITIES, true)) {
            $query->where('priority', $prioritas);
        }
    }

    /**
     * id orang tua yang punya anak di kelas tertentu (subquery).
     */
    private function subqueryOrangTuaKelas(int $idKelas): \Closure
    {
        return fn (QueryBuilder $sub) => $sub->select('siswa_orang_tua.id_orang_tua')
            ->from('siswa_orang_tua')
            ->join('siswa', 'siswa.id_siswa', '=', 'siswa_orang_tua.id_siswa')
            ->where('siswa.id_kelas', $idKelas);
    }

    /**
     * Jumlah orang tua sasaran tiap pengumuman (untuk "Dibaca X dari Y").
     * Kelas tertentu = orang tua yang anaknya di kelas itu; global = semua orang tua.
     * Dihitung dengan satu query agregat untuk seluruh halaman.
     *
     * @param  Collection<int, Announcement>  $items
     */
    private function isiJumlahPenerima(Collection $items): void
    {
        $idKelas = $items->pluck('class_id')->filter()->unique()->values();

        $perKelas = $idKelas->isEmpty() ? collect() : DB::table('siswa_orang_tua')
            ->join('siswa', 'siswa.id_siswa', '=', 'siswa_orang_tua.id_siswa')
            ->whereIn('siswa.id_kelas', $idKelas)
            ->groupBy('siswa.id_kelas')
            ->selectRaw('siswa.id_kelas as id_kelas, COUNT(DISTINCT siswa_orang_tua.id_orang_tua) as total')
            ->pluck('total', 'id_kelas');

        $global = $items->contains(fn (Announcement $a) => $a->class_id === null) ? OrangTua::count() : 0;

        foreach ($items as $announcement) {
            $announcement->setAttribute(
                'recipient_count',
                $announcement->class_id === null ? $global : (int) ($perKelas[$announcement->class_id] ?? 0),
            );
        }
    }

    private function perPage(Request $request): int
    {
        $perPage = (int) $request->query('per_page', self::PER_PAGE_DEFAULT);

        return min(max($perPage, 1), self::PER_PAGE_MAKS);
    }

    private function responsDaftar(Request $request, LengthAwarePaginator $paginator, array $metaTambahan = []): JsonResponse
    {
        return response()->json([
            'success' => true,
            'message' => 'Daftar pengumuman berhasil dimuat',
            'data' => AnnouncementResource::collection($paginator->getCollection())->resolve($request),
            'meta' => [
                'current_page' => $paginator->currentPage(),
                'last_page' => $paginator->lastPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
                ...$metaTambahan,
            ],
        ], 200);
    }

    /**
     * Respons satu pengumuman untuk Guru pembuat (dengan statistik pembaca).
     */
    private function responsGuru(Request $request, Announcement $announcement, string $message, int $status = 200): JsonResponse
    {
        $announcement->load(self::RELASI)->loadCount('reads');
        $this->isiJumlahPenerima(collect([$announcement]));

        return $this->responsSatu($request, $announcement, $message, $status);
    }

    private function responsSatu(Request $request, Announcement $announcement, string $message, int $status = 200): JsonResponse
    {
        return response()->json([
            'success' => true,
            'message' => $message,
            'data' => (new AnnouncementResource($announcement))->resolve($request),
        ], $status);
    }
}
