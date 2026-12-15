<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Api\Concerns\FormatCatatan;
use App\Http\Controllers\Controller;
use App\Models\CatatanPenghubung;
use App\Models\Siswa;
use App\Models\User;
use App\Services\PerilakuCatatan;
use Carbon\Carbon;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class CatatanController extends Controller
{
    use FormatCatatan;

    /**
     * Dapatkan daftar catatan penghubung.
     * Menerapkan aturan privasi SEC-02 ketat untuk Orang Tua.
     */
    public function index(Request $request): JsonResponse
    {
        $user = $request->user();
        $query = CatatanPenghubung::with(self::RELASI_CATATAN)->withCount('balasan');

        // Jika diminta hanya catatan induk (mode thread), sembunyikan record balasan dari daftar utama
        if ($request->boolean('hanya_induk')) {
            $query->whereNull('parent_id');
        }

        // Proteksi Privasi Wajib SEC-02:
        if ($user->role === 'orang_tua') {
            $idOrangTua = $user->orangTua?->id_orang_tua;
            $anakIds = Siswa::whereHas('orangTua', function ($q) use ($idOrangTua) {
                $q->where('orang_tua.id_orang_tua', $idOrangTua);
            })->pluck('id_siswa');

            $query->whereIn('id_siswa', $anakIds);
        } elseif ($user->role === 'guru') {
            // Guru dapat melihat catatan yang dikirim/diterima olehnya, atau siswa di kelas yang dia ampu
            $query->dapatDiaksesGuru($user);
        }
        // Admin: tidak dibatasi

        // Filter opsional
        if ($request->filled('id_siswa')) {
            $query->where('id_siswa', $request->query('id_siswa'));
        }

        if ($request->filled('kategori')) {
            $query->where('kategori', $request->query('kategori'));
        }

        if ($request->filled('status_dibaca')) {
            $query->where('status_dibaca', $request->query('status_dibaca'));
        }

        if ($request->filled('search')) {
            $keyword = $request->query('search');
            $query->where(function ($q) use ($keyword) {
                $q->where('isi_catatan', 'LIKE', "%{$keyword}%")
                    ->orWhere('kategori', 'LIKE', "%{$keyword}%")
                    ->orWhereHas('siswa', function ($sq) use ($keyword) {
                        $sq->where('nama', 'LIKE', "%{$keyword}%");
                    });
            });
        }

        if ($request->boolean('hanya_induk')) {
            // Urutkan thread berdasarkan aktivitas terakhir (balasan terbaru atau tanggal catatan induk)
            $query->orderByRaw(
                'COALESCE((SELECT MAX(b.tanggal) FROM catatan_penghubung b WHERE b.parent_id = catatan_penghubung.id_catatan), catatan_penghubung.tanggal) DESC'
            );
        } else {
            $query->orderBy('tanggal', 'DESC');
        }

        $daftarCatatan = $query->orderBy('id_catatan', 'DESC')->get();

        $data = $daftarCatatan->map(fn ($c) => $this->formatCatatanItem($c));

        return response()->json([
            'success' => true,
            'message' => 'Daftar catatan berhasil dimuat',
            'data' => $data,
        ], 200);
    }

    /**
     * Dapatkan detail satu catatan penghubung.
     * Otomatis menandai dibaca jika dibuka oleh penerima.
     */
    public function show(Request $request, int|string $id): JsonResponse
    {
        $user = $request->user();
        $catatan = CatatanPenghubung::with([
            ...self::RELASI_CATATAN,
            'balasan' => fn ($q) => $q->with(self::RELASI_CATATAN),
        ])->find($id);

        if (! $catatan) {
            return response()->json([
                'success' => false,
                'message' => 'Catatan tidak ditemukan.',
            ], 404);
        }

        // Proteksi Privasi SEC-02:
        if ($this->orangTuaTidakBerhak($user, $catatan)) {
            return $this->ditolak('Akses ditolak. Anda tidak berhak melihat catatan siswa ini.');
        }

        if ($this->guruTidakBerhak($user, $catatan)) {
            return $this->ditolak('Akses ditolak. Anda tidak berhak melihat catatan siswa ini.');
        }

        // Tandai dibaca jika user saat ini adalah penerima catatan induk
        if ((int) $catatan->id_penerima === (int) $user->id_user && $catatan->status_dibaca === 'belum_dibaca') {
            $catatan->update(['status_dibaca' => 'dibaca']);
            $catatan->status_dibaca = 'dibaca';
        }

        // Tandai juga balasan di dalam thread yang ditujukan ke user saat ini sebagai dibaca
        $idBalasanBelumDibaca = $catatan->balasan
            ->filter(fn (CatatanPenghubung $b) => (int) $b->id_penerima === (int) $user->id_user && $b->status_dibaca === 'belum_dibaca')
            ->pluck('id_catatan');

        if ($idBalasanBelumDibaca->isNotEmpty()) {
            CatatanPenghubung::whereIn('id_catatan', $idBalasanBelumDibaca)->update(['status_dibaca' => 'dibaca']);
            $catatan->balasan->each(function (CatatanPenghubung $b) use ($idBalasanBelumDibaca) {
                if ($idBalasanBelumDibaca->contains($b->id_catatan)) {
                    $b->status_dibaca = 'dibaca';
                }
            });
        }

        return response()->json([
            'success' => true,
            'message' => 'Detail catatan berhasil dimuat',
            'data' => $this->formatCatatanItem($catatan, sertakanBalasan: true),
        ], 200);
    }

    /**
     * Tambah catatan penghubung baru (khusus Guru / Admin).
     */
    public function store(Request $request): JsonResponse
    {
        $user = $request->user();

        // Hanya Guru atau Admin yang boleh membuat catatan utama
        if (! in_array($user->role, ['guru', 'admin'], true)) {
            return response()->json([
                'success' => false,
                'message' => 'Hanya Guru atau Administrator yang dapat membuat catatan baru.',
            ], 403);
        }

        $validated = $request->validate([
            'id_siswa' => 'required|exists:siswa,id_siswa',
            'isi_catatan' => 'nullable|string',
            'isi' => 'nullable|string',
            'kategori' => 'nullable|string|max:50',
            'tanggal' => 'nullable|date',
            'id_penerima' => 'nullable|exists:users,id_user',
            'lampiran_nama' => 'nullable|string|max:255',
            'lampiran_ukuran' => 'nullable|string|max:50',
            // Kategori Perilaku -> behavior_type (baik/skors) -> violation_ids bila skors
            ...PerilakuCatatan::rules(),
        ], PerilakuCatatan::messages());

        $isiTeks = trim($validated['isi_catatan'] ?? $validated['isi'] ?? '');
        if (empty($isiTeks)) {
            return response()->json([
                'success' => false,
                'message' => 'Isi catatan tidak boleh kosong.',
            ], 422);
        }

        if (mb_strlen($isiTeks) > CatatanPenghubung::MAKS_ISI) {
            return response()->json([
                'success' => false,
                'message' => 'Isi catatan maksimal ' . CatatanPenghubung::MAKS_ISI . ' karakter.',
            ], 422);
        }

        $siswa = Siswa::with('orangTua.user')->findOrFail($validated['id_siswa']);

        // Guru hanya boleh menulis catatan untuk siswa di kelas yang ia ampu
        if ($user->role === 'guru' && ! $user->guru?->bertanggungJawabAtas($siswa)) {
            return $this->ditolak('Akses ditolak. Siswa ini bukan tanggung jawab Anda.');
        }

        // Tentukan id_penerima secara otomatis jika tidak dikirim
        $idPenerima = $validated['id_penerima'] ?? null;

        // Penerima dari Guru wajib orang tua/wali siswa tersebut agar catatan tidak bocor ke pihak lain
        if ($idPenerima && $user->role === 'guru' && ! $siswa->orangTua->contains('id_user', (int) $idPenerima)) {
            return response()->json([
                'success' => false,
                'message' => 'Penerima catatan harus orang tua/wali dari siswa tersebut.',
            ], 422);
        }

        if (! $idPenerima) {
            $ortuUtama = $siswa->orangTua->first();
            $idPenerima = $ortuUtama?->id_user ?? $user->id_user;
        }

        $tanggal = ! empty($validated['tanggal']) ? Carbon::parse($validated['tanggal']) : now();

        // Sub-kategori perilaku & total poin skors dihitung server dari master pelanggaran
        $perilaku = PerilakuCatatan::dariInput($validated);

        $catatan = DB::transaction(function () use ($siswa, $user, $idPenerima, $validated, $tanggal, $isiTeks, $perilaku) {
            $catatan = CatatanPenghubung::create([
                'id_siswa' => $siswa->id_siswa,
                'id_pengirim' => $user->id_user,
                'id_penerima' => $idPenerima,
                'kategori' => $validated['kategori'] ?? 'Umum',
                ...$perilaku->atribut(),
                'tanggal' => $tanggal,
                'isi_catatan' => $isiTeks,
                'status_dibaca' => 'belum_dibaca',
                'lampiran_nama' => $validated['lampiran_nama'] ?? null,
                'lampiran_ukuran' => $validated['lampiran_ukuran'] ?? null,
            ]);

            $perilaku->lampirkanKe($catatan);

            return $catatan;
        });

        $catatan->load(self::RELASI_CATATAN);

        return response()->json([
            'success' => true,
            'message' => "Catatan untuk {$siswa->nama} berhasil disimpan",
            'data' => $this->formatCatatanItem($catatan),
        ], 201);
    }

    /**
     * Balas pesan catatan penghubung (dapat dipanggil Guru maupun Orang Tua).
     */
    public function reply(Request $request, int|string $id): JsonResponse
    {
        $user = $request->user();
        $catatanAsal = CatatanPenghubung::with(['siswa.orangTua.user', 'siswa.kelas.waliGuru', 'pengirim', 'penerima'])->find($id);

        if (! $catatanAsal) {
            return response()->json([
                'success' => false,
                'message' => 'Catatan yang dibalas tidak ditemukan.',
            ], 404);
        }

        // Proteksi Privasi SEC-02:
        if ($this->orangTuaTidakBerhak($user, $catatanAsal)) {
            return $this->ditolak('Akses ditolak. Anda tidak berhak membalas catatan siswa ini.');
        }

        if ($this->guruTidakBerhak($user, $catatanAsal)) {
            return $this->ditolak('Akses ditolak. Anda tidak berhak membalas catatan siswa ini.');
        }

        $validated = $request->validate([
            'isi_catatan' => 'nullable|string',
            'isi' => 'nullable|string',
        ]);

        $isiTeks = trim($validated['isi_catatan'] ?? $validated['isi'] ?? '');
        if (empty($isiTeks)) {
            return response()->json([
                'success' => false,
                'message' => 'Isi balasan tidak boleh kosong.',
            ], 422);
        }

        // Tentukan id_penerima balasan agar pesan tidak pernah terkirim ke diri sendiri
        if ($user->role === 'orang_tua') {
            $pengirimAsalBukanOrtu = $catatanAsal->pengirim && $catatanAsal->pengirim->role !== 'orang_tua';
            if ((int) $catatanAsal->id_pengirim !== (int) $user->id_user && $pengirimAsalBukanOrtu) {
                // Orang tua membalas catatan dari Guru / Admin
                $idPenerima = $catatanAsal->id_pengirim;
            } else {
                // Orang tua menindaklanjuti pesannya sendiri (atau sesama orang tua):
                // arahkan ke wali kelas siswa, atau penerima asal bila bukan orang tua
                $idWaliKelas = $catatanAsal->siswa?->kelas?->waliGuru?->id_user;
                $penerimaAsalBukanOrtu = $catatanAsal->penerima && $catatanAsal->penerima->role !== 'orang_tua';
                $idPenerima = $idWaliKelas
                    ?? ($penerimaAsalBukanOrtu ? $catatanAsal->id_penerima : $catatanAsal->id_pengirim);
            }
        } else {
            // Guru / Admin membalas: prioritaskan pengirim asal bila orang tua, selain itu orang tua pertama siswa
            if ($catatanAsal->pengirim?->role === 'orang_tua') {
                $idPenerima = $catatanAsal->id_pengirim;
            } else {
                $ortu = $catatanAsal->siswa?->orangTua->first();
                $idPenerima = $ortu?->id_user ?? $catatanAsal->id_penerima;
            }
        }

        // Tandai catatan asal sebagai sudah dibaca hanya jika dibalas oleh pihak lain (bukan pengirim sendiri)
        if ((int) $catatanAsal->id_pengirim !== (int) $user->id_user) {
            $catatanAsal->update(['status_dibaca' => 'dibaca']);
        }

        // Arahkan balasan ke catatan induk (thread 1 level agar seluruh percakapan tetap menyatu)
        $idInduk = $catatanAsal->parent_id ?? $catatanAsal->id_catatan;

        // Buat record balasan di catatan_penghubung
        $balasan = CatatanPenghubung::create([
            'parent_id' => $idInduk,
            'id_siswa' => $catatanAsal->id_siswa,
            'id_pengirim' => $user->id_user,
            'id_penerima' => $idPenerima,
            'kategori' => $catatanAsal->kategori,
            'tanggal' => now(),
            'isi_catatan' => $isiTeks,
            'status_dibaca' => 'belum_dibaca',
            'lampiran_nama' => null,
            'lampiran_ukuran' => null,
        ]);

        $balasan->load(self::RELASI_CATATAN);

        return response()->json([
            'success' => true,
            'message' => 'Balasan berhasil dikirim',
            'data' => $this->formatCatatanItem($balasan),
        ], 201);
    }

    /**
     * Tandai catatan telah dibaca secara eksplisit.
     */
    public function markAsRead(Request $request, int|string $id): JsonResponse
    {
        $user = $request->user();
        $catatan = CatatanPenghubung::with('siswa')->find($id);

        if (! $catatan) {
            return response()->json([
                'success' => false,
                'message' => 'Catatan tidak ditemukan.',
            ], 404);
        }

        // Proteksi Privasi SEC-02:
        if ($this->orangTuaTidakBerhak($user, $catatan)) {
            return $this->ditolak('Akses ditolak. Anda tidak berhak mengubah catatan siswa ini.');
        }

        if ($this->guruTidakBerhak($user, $catatan)) {
            return $this->ditolak('Akses ditolak. Anda tidak berhak mengubah catatan ini.');
        }

        $catatan->update(['status_dibaca' => 'dibaca']);

        return response()->json([
            'success' => true,
            'message' => 'Catatan berhasil ditandai telah dibaca.',
            'data' => [
                'id_catatan' => $catatan->id_catatan,
                'status_dibaca' => 'dibaca',
            ],
        ], 200);
    }

    /**
     * True bila user adalah Orang Tua dan siswa pada catatan bukan anak tertautnya (SEC-02).
     */
    private function orangTuaTidakBerhak(User $user, CatatanPenghubung $catatan): bool
    {
        if ($user->role !== 'orang_tua') {
            return false;
        }

        $idOrangTua = $user->orangTua?->id_orang_tua;
        if (! $idOrangTua) {
            return true;
        }

        return ! $catatan->siswa?->orangTua()
            ->where('orang_tua.id_orang_tua', $idOrangTua)
            ->exists();
    }

    /**
     * True bila user adalah Guru dan catatan berada di luar cakupan aksesnya.
     */
    private function guruTidakBerhak(User $user, CatatanPenghubung $catatan): bool
    {
        return $user->role === 'guru'
            && ! CatatanPenghubung::whereKey($catatan->id_catatan)->dapatDiaksesGuru($user)->exists();
    }

    private function ditolak(string $message): JsonResponse
    {
        return response()->json([
            'success' => false,
            'message' => $message,
        ], 403);
    }
}
