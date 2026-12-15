<?php

namespace Tests\Feature;

use App\Models\Kelas;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

/**
 * Jadwal pelajaran kelas berbasis gambar.
 * Seeder: Bapak Ahmad (guru) = wali 7A, Ibu Nurul (guru_nurul) = wali 7B,
 * ortu (Ibu Siti) = orang tua Ahmad Rizki (7A), ortu_citra = orang tua Citra (7B).
 */
class JadwalKelasApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
        Storage::fake('public');
    }

    private function sebagai(string $username): static
    {
        $user = User::where('username', $username)->firstOrFail();
        $this->app['auth']->forgetGuards();

        return $this->withHeader('Authorization', 'Bearer '.$user->createToken('test')->plainTextToken);
    }

    private function kelas(string $nama): Kelas
    {
        return Kelas::where('nama_kelas', $nama)->firstOrFail();
    }

    private function unggah(string $username, Kelas $kelas, ?UploadedFile $file): TestResponse
    {
        return $this->sebagai($username)->post(
            "/api/classes/{$kelas->id_kelas}/schedule-image",
            $file ? ['schedule_image' => $file] : [],
            ['Accept' => 'application/json'],
        );
    }

    /** URL absolut -> path relatif agar bisa di-GET di test. */
    private function pathDari(string $url): string
    {
        return parse_url($url, PHP_URL_PATH);
    }

    // ==================== UNGGAH / GANTI ====================

    public function test_wali_kelas_mengunggah_jadwal_dan_mendapat_url_publik(): void
    {
        $kelas = $this->kelas('7A');

        $res = $this->unggah('guru', $kelas, UploadedFile::fake()->image('jadwal 7A.png', 1200, 800));

        $res->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('message', 'Jadwal pelajaran kelas 7A berhasil diperbarui')
            ->assertJsonPath('data.id_kelas', $kelas->id_kelas)
            ->assertJsonPath('data.can_update_schedule', true);

        $path = $kelas->refresh()->schedule_image_path;
        $this->assertNotNull($path);
        $this->assertStringStartsWith('schedules/', $path);
        Storage::disk('public')->assertExists($path);

        $url = $res->json('data.schedule_image_url');
        $this->assertStringEndsWith("/api/classes/{$kelas->id_kelas}/schedule-image/".basename($path), $url);

        // URL dapat dibuka tanpa token (untuk Image.network)
        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => ''])->get($this->pathDari($url))
            ->assertOk()
            ->assertHeader('Content-Type', 'image/png')
            ->assertHeader('X-Content-Type-Options', 'nosniff');
    }

    public function test_mengganti_jadwal_menghapus_file_lama_dan_url_lama_tidak_berlaku(): void
    {
        $kelas = $this->kelas('7A');

        $urlLama = $this->unggah('guru', $kelas, UploadedFile::fake()->image('lama.png'))
            ->assertOk()->json('data.schedule_image_url');
        $pathLama = $kelas->refresh()->schedule_image_path;

        $urlBaru = $this->unggah('guru', $kelas, UploadedFile::fake()->image('baru.jpg'))
            ->assertOk()->json('data.schedule_image_url');
        $pathBaru = $kelas->refresh()->schedule_image_path;

        $this->assertNotSame($pathLama, $pathBaru);
        $this->assertNotSame($urlLama, $urlBaru);
        Storage::disk('public')->assertMissing($pathLama);
        Storage::disk('public')->assertExists($pathBaru);
        $this->assertCount(1, Storage::disk('public')->files('schedules'));

        $this->get($this->pathDari($urlLama))->assertNotFound();
        $this->get($this->pathDari($urlBaru))->assertOk()->assertHeader('Content-Type', 'image/jpeg');
    }

    public function test_guru_bukan_wali_kelas_tidak_dapat_mengubah_jadwal(): void
    {
        $kelas = $this->kelas('7A');

        $this->unggah('guru_nurul', $kelas, UploadedFile::fake()->image('jadwal.png'))
            ->assertForbidden()
            ->assertJsonPath('success', false)
            ->assertJsonPath('message', 'Akses ditolak. Hanya wali kelas 7A yang dapat mengubah jadwal pelajaran.');

        $this->assertNull($kelas->refresh()->schedule_image_path);
        $this->assertSame([], Storage::disk('public')->allFiles());
    }

    public function test_orang_tua_dan_admin_tidak_dapat_mengunggah_jadwal(): void
    {
        $kelas = $this->kelas('7A');

        $this->unggah('ortu', $kelas, UploadedFile::fake()->image('jadwal.png'))->assertForbidden();
        $this->unggah('admin', $kelas, UploadedFile::fake()->image('jadwal.png'))->assertForbidden();

        $this->assertNull($kelas->refresh()->schedule_image_path);
        $this->assertSame([], Storage::disk('public')->allFiles());
    }

    public function test_validasi_file_jadwal(): void
    {
        $kelas = $this->kelas('7A');

        $this->unggah('guru', $kelas, null)
            ->assertUnprocessable()
            ->assertJsonPath('message', 'Pilih gambar jadwal pelajaran terlebih dahulu.');

        $this->unggah('guru', $kelas, UploadedFile::fake()->create('jadwal.pdf', 100, 'application/pdf'))
            ->assertUnprocessable()
            ->assertJsonPath('errors.schedule_image.0', 'Gambar jadwal harus berformat JPG atau PNG.');

        $this->unggah('guru', $kelas, UploadedFile::fake()->image('jadwal.gif'))
            ->assertUnprocessable()
            ->assertJsonPath('errors.schedule_image.0', 'Gambar jadwal harus berformat JPG atau PNG.');

        $this->unggah('guru', $kelas, UploadedFile::fake()->image('besar.png')->size(5121))
            ->assertUnprocessable()
            ->assertJsonPath('errors.schedule_image.0', 'Ukuran gambar jadwal maksimal 5 MB.');

        $this->assertNull($kelas->refresh()->schedule_image_path);
        $this->assertSame([], Storage::disk('public')->allFiles());
    }

    public function test_kelas_tidak_ditemukan_dan_tanpa_login(): void
    {
        $this->sebagai('guru')->postJson('/api/classes/99999/schedule-image')
            ->assertNotFound()
            ->assertJsonPath('message', 'Data kelas tidak ditemukan.');

        $this->app['auth']->forgetGuards();
        $kelas = $this->kelas('7A');
        $this->withHeaders(['Authorization' => ''])
            ->postJson("/api/classes/{$kelas->id_kelas}/schedule-image")
            ->assertUnauthorized();
        $this->getJson("/api/classes/{$kelas->id_kelas}")->assertUnauthorized();
    }

    // ==================== DETAIL KELAS ====================

    public function test_wali_kelas_melihat_detail_kelas_beserta_daftar_siswa(): void
    {
        $kelas = $this->kelas('7A');

        $res = $this->sebagai('guru')->getJson("/api/classes/{$kelas->id_kelas}");

        $res->assertOk()
            ->assertJsonPath('data.nama_kelas', '7A')
            ->assertJsonPath('data.wali_kelas', 'Bapak Ahmad')
            ->assertJsonPath('data.total_siswa', 4)
            ->assertJsonPath('data.schedule_image_url', null)
            ->assertJsonPath('data.can_update_schedule', true)
            ->assertJsonStructure(['data' => ['siswa' => [['id_siswa', 'nis', 'nama', 'perempuan', 'jumlah_catatan']]]]);

        $this->assertSame(
            ['Ahmad Rizki', 'Aisyah Putri', 'Budi Santoso', 'Siti Aisyah'],
            array_column($res->json('data.siswa'), 'nama'),
        );

        $this->sebagai('guru_nurul')->getJson("/api/classes/{$kelas->id_kelas}")
            ->assertForbidden()
            ->assertJsonPath('message', 'Akses ditolak. Anda bukan wali kelas ini.');
    }

    public function test_orang_tua_hanya_melihat_jadwal_kelas_anaknya_tanpa_data_teman_sekelas(): void
    {
        $kelas7A = $this->kelas('7A');
        $this->unggah('guru', $kelas7A, UploadedFile::fake()->image('jadwal.png'))->assertOk();

        $res = $this->sebagai('ortu')->getJson("/api/classes/{$kelas7A->id_kelas}");
        $res->assertOk()
            ->assertJsonPath('data.nama_kelas', '7A')
            ->assertJsonPath('data.can_update_schedule', false)
            ->assertJsonMissingPath('data.siswa');
        $this->assertNotNull($res->json('data.schedule_image_url'));

        $kelas7B = $this->kelas('7B');
        $this->sebagai('ortu')->getJson("/api/classes/{$kelas7B->id_kelas}")
            ->assertForbidden()
            ->assertJsonPath('message', 'Akses ditolak. Anak Anda tidak terdaftar di kelas ini.');

        $this->sebagai('admin')->getJson("/api/classes/{$kelas7A->id_kelas}")->assertForbidden();
    }

    public function test_daftar_anak_orang_tua_menyertakan_url_jadwal_kelas(): void
    {
        $this->sebagai('ortu')->getJson('/api/orang-tua/anak')
            ->assertOk()
            ->assertJsonPath('data.0.schedule_image_url', null);

        $kelas = $this->kelas('7A');
        $url = $this->unggah('guru', $kelas, UploadedFile::fake()->image('jadwal.png'))->json('data.schedule_image_url');

        $this->sebagai('ortu')->getJson('/api/orang-tua/anak')
            ->assertOk()
            ->assertJsonPath('data.0.schedule_image_url', $url);
    }

    // ==================== FILE GAMBAR ====================

    public function test_file_gambar_hanya_dapat_diakses_dengan_nama_file_yang_benar(): void
    {
        $kelas = $this->kelas('7A');

        $this->get("/api/classes/{$kelas->id_kelas}/schedule-image/".str_repeat('a', 40).'.png')
            ->assertNotFound()
            ->assertJsonPath('message', 'Gambar jadwal pelajaran tidak ditemukan.');

        $url = $this->unggah('guru', $kelas, UploadedFile::fake()->image('jadwal.png'))->json('data.schedule_image_url');
        $nama = basename($url);

        $this->get("/api/classes/{$kelas->id_kelas}/schedule-image/".str_repeat('b', 40).'.png')->assertNotFound();
        $this->get('/api/classes/'.$this->kelas('7B')->id_kelas."/schedule-image/{$nama}")->assertNotFound();
        $this->get("/api/classes/{$kelas->id_kelas}/schedule-image/..%2F.env")->assertNotFound();
        $this->get("/api/classes/{$kelas->id_kelas}/schedule-image/{$nama}")
            ->assertOk()
            ->assertHeader('Cache-Control', 'max-age=86400, public');
    }

    public function test_admin_menghapus_kelas_ikut_menghapus_file_jadwal(): void
    {
        $guru = User::where('username', 'guru')->firstOrFail()->guru;
        $kelas = Kelas::create([
            'nama_kelas' => '8C',
            'tingkat' => '8',
            'tahun_ajaran' => '2026/2027',
            'id_wali_guru' => $guru->id_guru,
        ]);

        $this->unggah('guru', $kelas, UploadedFile::fake()->image('jadwal.png'))->assertOk();
        $path = $kelas->refresh()->schedule_image_path;
        Storage::disk('public')->assertExists($path);

        $this->sebagai('admin')->deleteJson("/api/admin/kelas/{$kelas->id_kelas}")->assertOk();

        Storage::disk('public')->assertMissing($path);
    }
}
