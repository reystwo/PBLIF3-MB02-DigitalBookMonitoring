<?php

namespace Tests\Feature;

use App\Http\Resources\AnnouncementResource;
use App\Models\Announcement;
use App\Models\AnnouncementRead;
use App\Models\Kelas;
use App\Models\OrangTua;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

/**
 * Fitur Pengumuman (Guru -> Orang Tua).
 * Seeder: guru = Bapak Ahmad (wali 7A), guru_nurul = Ibu Nurul (wali 7B),
 * ortu = orang tua Ahmad Rizki (7A), ortu_citra = orang tua Citra Lestari (7B).
 */
class AnnouncementApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
        Storage::fake(Announcement::DISK);
    }

    private function sebagai(string $username): static
    {
        $user = User::where('username', $username)->firstOrFail();
        // Guard di-reset agar user hasil request sebelumnya tidak ikut ter-cache
        $this->app['auth']->forgetGuards();

        return $this->withHeader('Authorization', 'Bearer '.$user->createToken('test')->plainTextToken);
    }

    private function idKelas(string $nama): int
    {
        return Kelas::where('nama_kelas', $nama)->value('id_kelas');
    }

    private function idOrangTua(string $username): int
    {
        return User::where('username', $username)->firstOrFail()->orangTua->id_orang_tua;
    }

    private function buatPengumuman(string $guru, ?string $kelas, array $atribut = []): Announcement
    {
        return Announcement::create([
            'teacher_id' => User::where('username', $guru)->firstOrFail()->guru->id_guru,
            'class_id' => $kelas ? $this->idKelas($kelas) : null,
            'title' => 'Pengumuman',
            'content' => 'Isi pengumuman',
            'priority' => Announcement::PRIORITY_NORMAL,
            'published_at' => now()->subHour(),
            ...$atribut,
        ]);
    }

    private function pdf(string $nama = 'jadwal.pdf', int $kb = 200): UploadedFile
    {
        return UploadedFile::fake()->create($nama, $kb, 'application/pdf');
    }

    /** Jumlah orang tua yang anaknya terdaftar di kelas (sasaran pengumuman kelas). */
    private function jumlahOrangTuaKelas(string $kelas): int
    {
        return DB::table('siswa_orang_tua')
            ->join('siswa', 'siswa.id_siswa', '=', 'siswa_orang_tua.id_siswa')
            ->where('siswa.id_kelas', $this->idKelas($kelas))
            ->distinct()
            ->count('siswa_orang_tua.id_orang_tua');
    }

    // ==================== GURU: BUAT ====================

    public function test_guru_membuat_pengumuman_global_penting_dengan_lampiran_pdf(): void
    {
        $idGuruLain = User::where('username', 'guru_nurul')->first()->guru->id_guru;

        $res = $this->sebagai('guru')->post('/api/pengumuman', [
            'title' => '  Libur Semester  ',
            'content' => 'Sekolah libur mulai 20 Desember.',
            'priority' => 'important',
            'teacher_id' => $idGuruLain, // diabaikan: pembuat selalu dari akun login
            'attachment' => $this->pdf(),
        ], ['Accept' => 'application/json']);

        $res->assertCreated()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.title', 'Libur Semester')
            ->assertJsonPath('data.class_id', null)
            ->assertJsonPath('data.target_label', 'Semua Kelas')
            ->assertJsonPath('data.is_important', true)
            ->assertJsonPath('data.teacher.name', 'Bapak Ahmad')
            ->assertJsonPath('data.attachment.name', 'jadwal.pdf')
            ->assertJsonPath('data.attachment.type', 'pdf')
            ->assertJsonPath('data.read_count', 0)
            ->assertJsonPath('data.recipient_count', OrangTua::count());

        $pengumuman = Announcement::findOrFail($res->json('data.id'));
        $this->assertSame(User::where('username', 'guru')->first()->guru->id_guru, $pengumuman->teacher_id);
        $this->assertNotNull($pengumuman->published_at);
        Storage::disk(Announcement::DISK)->assertExists($pengumuman->attachment_path);
    }

    public function test_guru_hanya_bisa_menargetkan_kelas_yang_diampu(): void
    {
        $this->sebagai('guru')->postJson('/api/pengumuman', [
            'title' => 'Rapat', 'content' => 'Rapat orang tua', 'class_id' => $this->idKelas('7B'),
        ])->assertStatus(422)->assertJsonValidationErrors('class_id');

        $this->sebagai('guru')->postJson('/api/pengumuman', [
            'title' => 'Rapat', 'content' => 'Rapat orang tua', 'class_id' => $this->idKelas('7A'),
        ])->assertCreated()
            ->assertJsonPath('data.target_label', 'Kelas 7A')
            ->assertJsonPath('data.priority', 'normal')
            ->assertJsonPath('data.recipient_count', $this->jumlahOrangTuaKelas('7A'));
    }

    public function test_daftar_kelas_tujuan_hanya_kelas_yang_diampu(): void
    {
        $this->sebagai('guru')->getJson('/api/pengumuman/kelas')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.nama_kelas', '7A');

        $this->sebagai('ortu')->getJson('/api/pengumuman/kelas')->assertForbidden();
    }

    public function test_validasi_isi_dan_lampiran(): void
    {
        $this->sebagai('guru')->postJson('/api/pengumuman', ['title' => '   ', 'content' => ''])
            ->assertStatus(422)
            ->assertJsonValidationErrors(['title', 'content']);

        $this->sebagai('guru')->post('/api/pengumuman', [
            'title' => 'Judul', 'content' => 'Isi',
            'attachment' => UploadedFile::fake()->create('virus.exe', 10, 'application/x-msdownload'),
        ], ['Accept' => 'application/json'])
            ->assertStatus(422)
            ->assertJsonPath('errors.attachment.0', 'Lampiran harus berupa gambar JPG/PNG atau dokumen PDF.');

        $this->sebagai('guru')->post('/api/pengumuman', [
            'title' => 'Judul', 'content' => 'Isi', 'attachment' => $this->pdf('besar.pdf', 5121),
        ], ['Accept' => 'application/json'])
            ->assertStatus(422)
            ->assertJsonPath('errors.attachment.0', 'Ukuran lampiran maksimal 5 MB.');

        $this->assertSame(0, Announcement::count());
        $this->assertSame([], Storage::disk(Announcement::DISK)->allFiles());
    }

    // ==================== OTORISASI / IDOR ====================

    public function test_orang_tua_tidak_bisa_membuat_mengubah_atau_menghapus(): void
    {
        $pengumuman = $this->buatPengumuman('guru', null);

        $this->sebagai('ortu')->postJson('/api/pengumuman', ['title' => 'X', 'content' => 'Y'])->assertForbidden();
        $this->sebagai('ortu')->putJson("/api/pengumuman/{$pengumuman->id}", ['title' => 'X'])->assertForbidden();
        $this->sebagai('ortu')->deleteJson("/api/pengumuman/{$pengumuman->id}")->assertForbidden();
        $this->sebagai('admin')->getJson('/api/pengumuman')->assertForbidden();

        $this->assertSame('Pengumuman', $pengumuman->fresh()->title);
    }

    public function test_guru_tidak_bisa_melihat_mengubah_atau_menghapus_pengumuman_guru_lain(): void
    {
        $milikNurul = $this->buatPengumuman('guru_nurul', '7B', ['title' => 'Milik Bu Nurul']);

        $this->sebagai('guru')->getJson("/api/pengumuman/{$milikNurul->id}")
            ->assertForbidden()
            ->assertJsonPath('message', 'Akses ditolak. Pengumuman ini bukan milik Anda.');
        $this->sebagai('guru')->putJson("/api/pengumuman/{$milikNurul->id}", ['title' => 'Diretas'])->assertForbidden();
        $this->sebagai('guru')->deleteJson("/api/pengumuman/{$milikNurul->id}")->assertForbidden();

        // Daftar guru hanya berisi pengumuman miliknya
        $this->sebagai('guru')->getJson('/api/pengumuman')->assertOk()->assertJsonPath('meta.total', 0);

        $this->assertSame('Milik Bu Nurul', $milikNurul->fresh()->title);
        $this->sebagai('guru')->getJson('/api/pengumuman/999999')->assertNotFound();
    }

    // ==================== GURU: UBAH & HAPUS ====================

    public function test_update_multipart_mengganti_lalu_menghapus_lampiran(): void
    {
        $buat = $this->sebagai('guru')->post('/api/pengumuman', [
            'title' => 'Lomba', 'content' => 'Info lomba', 'attachment' => $this->pdf(),
        ], ['Accept' => 'application/json'])->assertCreated();
        $pathLama = Announcement::findOrFail($buat->json('data.id'))->attachment_path;

        // Multipart dari Flutter: POST + _method=PUT; string kosong = semua kelas
        $this->sebagai('guru')->post("/api/pengumuman/{$buat->json('data.id')}", [
            '_method' => 'PUT',
            'title' => 'Lomba (Revisi)',
            'content' => 'Info lomba terbaru',
            'class_id' => '',
            'priority' => 'important',
            'attachment' => UploadedFile::fake()->image('poster.png', 300, 300),
        ], ['Accept' => 'application/json'])
            ->assertOk()
            ->assertJsonPath('data.title', 'Lomba (Revisi)')
            ->assertJsonPath('data.class_id', null)
            ->assertJsonPath('data.is_important', true)
            ->assertJsonPath('data.attachment.name', 'poster.png')
            ->assertJsonPath('data.attachment.type', 'image');

        $pengumuman = Announcement::findOrFail($buat->json('data.id'));
        Storage::disk(Announcement::DISK)->assertMissing($pathLama);
        Storage::disk(Announcement::DISK)->assertExists($pengumuman->attachment_path);

        $this->sebagai('guru')->patchJson("/api/pengumuman/{$pengumuman->id}", ['remove_attachment' => true])
            ->assertOk()
            ->assertJsonPath('data.attachment', null)
            ->assertJsonPath('data.title', 'Lomba (Revisi)');

        Storage::disk(Announcement::DISK)->assertMissing($pengumuman->attachment_path);
    }

    public function test_hapus_pengumuman_ikut_menghapus_file_dan_tanda_baca(): void
    {
        $buat = $this->sebagai('guru')->post('/api/pengumuman', [
            'title' => 'Hapus', 'content' => 'Akan dihapus', 'attachment' => $this->pdf(),
        ], ['Accept' => 'application/json'])->assertCreated();
        $pengumuman = Announcement::findOrFail($buat->json('data.id'));
        $this->sebagai('ortu')->getJson("/api/pengumuman/{$pengumuman->id}")->assertOk();

        $this->sebagai('guru')->deleteJson("/api/pengumuman/{$pengumuman->id}")
            ->assertOk()
            ->assertJsonPath('message', 'Pengumuman "Hapus" berhasil dihapus');

        $this->assertDatabaseMissing('announcements', ['id' => $pengumuman->id]);
        $this->assertSame(0, AnnouncementRead::count());
        Storage::disk(Announcement::DISK)->assertMissing($pengumuman->attachment_path);
    }

    public function test_pindah_kelas_menghapus_tanda_baca_orang_tua_di_luar_kelas_baru(): void
    {
        $pengumuman = $this->buatPengumuman('guru', null);
        $this->sebagai('ortu')->getJson("/api/pengumuman/{$pengumuman->id}")->assertOk();
        $this->sebagai('ortu_citra')->getJson("/api/pengumuman/{$pengumuman->id}")->assertOk();

        $this->sebagai('guru')->patchJson("/api/pengumuman/{$pengumuman->id}", ['class_id' => $this->idKelas('7A')])
            ->assertOk()
            ->assertJsonPath('data.read_count', 1);

        $this->assertDatabaseHas('announcement_reads', ['parent_id' => $this->idOrangTua('ortu')]);
        $this->assertDatabaseMissing('announcement_reads', ['parent_id' => $this->idOrangTua('ortu_citra')]);
    }

    // ==================== ORANG TUA: DAFTAR & DETAIL ====================

    public function test_orang_tua_hanya_melihat_pengumuman_global_dan_kelas_anaknya(): void
    {
        $global = $this->buatPengumuman('guru', null, ['title' => 'Global', 'published_at' => now()->subDays(1)]);
        $kelas7A = $this->buatPengumuman('guru', '7A', ['title' => '7A Penting', 'priority' => 'important', 'published_at' => now()->subDays(3)]);
        $this->buatPengumuman('guru_nurul', '7B', ['title' => '7B']);
        $this->buatPengumuman('guru', null, ['title' => 'Terjadwal', 'published_at' => now()->addDay()]);

        // Penting lebih dulu walau lebih lama, lalu yang terbaru
        $this->sebagai('ortu')->getJson('/api/pengumuman')
            ->assertOk()
            ->assertJsonPath('meta.total', 2)
            ->assertJsonPath('meta.unread_count', 2)
            ->assertJsonPath('data.0.id', $kelas7A->id)
            ->assertJsonPath('data.1.id', $global->id)
            ->assertJsonPath('data.0.is_read', false)
            ->assertJsonMissingPath('data.0.read_count');

        $judul7B = collect($this->sebagai('ortu_citra')->getJson('/api/pengumuman')->json('data'))->pluck('title')->all();
        $this->assertEqualsCanonicalizing(['Global', '7B'], $judul7B);
    }

    public function test_orang_tua_tidak_bisa_membuka_pengumuman_kelas_lain(): void
    {
        $kelas7B = $this->buatPengumuman('guru_nurul', '7B');
        $terjadwal = $this->buatPengumuman('guru', null, ['published_at' => now()->addDay()]);

        $this->sebagai('ortu')->getJson("/api/pengumuman/{$kelas7B->id}")
            ->assertForbidden()
            ->assertJsonPath('message', 'Akses ditolak. Pengumuman ini tidak ditujukan untuk kelas anak Anda.');
        $this->sebagai('ortu')->getJson("/api/pengumuman/{$terjadwal->id}")->assertForbidden();

        $this->assertSame(0, AnnouncementRead::count());
    }

    public function test_membuka_detail_mencatat_dibaca_sekali_dan_terlihat_oleh_guru(): void
    {
        $pengumuman = $this->buatPengumuman('guru', '7A', ['title' => 'Kunjungan Museum']);
        $this->buatPengumuman('guru', null, ['title' => 'Lainnya']);

        $this->sebagai('ortu')->getJson("/api/pengumuman/{$pengumuman->id}")
            ->assertOk()
            ->assertJsonPath('data.is_read', true)
            ->assertJsonMissingPath('data.readers');
        $this->sebagai('ortu')->getJson("/api/pengumuman/{$pengumuman->id}")->assertOk();

        $this->assertSame(1, AnnouncementRead::where('announcement_id', $pengumuman->id)->count());

        $this->sebagai('ortu')->getJson('/api/pengumuman?status=unread')
            ->assertOk()
            ->assertJsonPath('meta.total', 1)
            ->assertJsonPath('meta.unread_count', 1)
            ->assertJsonPath('data.0.title', 'Lainnya');
        $this->sebagai('ortu')->getJson('/api/pengumuman?status=read')
            ->assertJsonPath('data.0.is_read', true)
            ->assertJsonPath('data.0.title', 'Kunjungan Museum');

        $daftarGuru = collect($this->sebagai('guru')->getJson('/api/pengumuman')->json('data'))->keyBy('id');
        $this->assertSame(1, $daftarGuru[$pengumuman->id]['read_count']);
        $this->assertSame($this->jumlahOrangTuaKelas('7A'), $daftarGuru[$pengumuman->id]['recipient_count']);

        $this->sebagai('guru')->getJson("/api/pengumuman/{$pengumuman->id}")
            ->assertOk()
            ->assertJsonPath('data.readers.0.name', 'Ibu Siti Nurhaliza')
            ->assertJsonMissingPath('data.is_read');
    }

    public function test_filter_prioritas(): void
    {
        $this->buatPengumuman('guru', null, ['title' => 'Biasa']);
        $this->buatPengumuman('guru', null, ['title' => 'Penting', 'priority' => 'important']);

        $this->sebagai('ortu')->getJson('/api/pengumuman?priority=important')
            ->assertOk()
            ->assertJsonPath('meta.total', 1)
            ->assertJsonPath('data.0.title', 'Penting');

        $this->sebagai('guru')->getJson('/api/pengumuman?priority=normal')
            ->assertOk()
            ->assertJsonPath('meta.total', 1)
            ->assertJsonPath('data.0.title', 'Biasa');
    }

    // ==================== LAMPIRAN ====================

    public function test_lampiran_hanya_bisa_dibuka_lewat_url_bertanda_tangan(): void
    {
        $buat = $this->sebagai('guru')->post('/api/pengumuman', [
            'title' => 'Brosur', 'content' => 'Lihat lampiran', 'attachment' => $this->pdf('brosur.pdf'),
        ], ['Accept' => 'application/json'])->assertCreated();
        $id = $buat->json('data.id');

        $lampiran = $this->sebagai('ortu')->getJson("/api/pengumuman/{$id}")->json('data.attachment');

        $this->app['auth']->forgetGuards();
        $this->withoutHeader('Authorization');

        $this->get($lampiran['url'])
            ->assertOk()
            ->assertHeader('Content-Type', 'application/pdf')
            ->assertHeader('Content-Disposition', 'inline; filename=brosur.pdf');
        $this->get($lampiran['download_url'])
            ->assertOk()
            ->assertHeader('Content-Disposition', 'attachment; filename=brosur.pdf');

        $this->getJson("/api/pengumuman/{$id}/lampiran")->assertForbidden();
        $this->getJson($lampiran['url'].'0')->assertForbidden();

        $this->travel(AnnouncementResource::MENIT_URL_LAMPIRAN + 1)->minutes();
        $this->getJson($lampiran['url'])->assertForbidden();
    }

    // ==================== ADMIN ====================

    public function test_admin_menghapus_kelas_ikut_menghapus_pengumuman_dan_filenya(): void
    {
        $guru = User::where('username', 'guru')->first()->guru;
        $kelasKosong = Kelas::create([
            'nama_kelas' => '9Z', 'tingkat' => '9', 'tahun_ajaran' => '2026/2027', 'id_wali_guru' => $guru->id_guru,
        ]);

        $buat = $this->sebagai('guru')->post('/api/pengumuman', [
            'title' => 'Khusus 9Z', 'content' => 'Isi', 'class_id' => $kelasKosong->id_kelas, 'attachment' => $this->pdf(),
        ], ['Accept' => 'application/json'])->assertCreated();
        $path = Announcement::findOrFail($buat->json('data.id'))->attachment_path;

        $this->sebagai('admin')->deleteJson("/api/admin/kelas/{$kelasKosong->id_kelas}")->assertOk();

        $this->assertDatabaseMissing('announcements', ['id' => $buat->json('data.id')]);
        Storage::disk(Announcement::DISK)->assertMissing($path);
    }
}
