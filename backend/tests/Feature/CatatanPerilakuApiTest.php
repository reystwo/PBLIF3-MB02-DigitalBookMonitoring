<?php

namespace Tests\Feature;

use App\Models\CatatanPenghubung;
use App\Models\Siswa;
use App\Models\User;
use App\Models\ViolationType;
use Database\Seeders\DatabaseSeeder;
use Database\Seeders\ViolationTypeSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

/**
 * Catatan kategori Perilaku: sub-kategori Baik / Skors + daftar pelanggaran & total poin.
 * Seeder: Bapak Ahmad (guru) = wali 7A; Budi Santoso (7A) dengan orang tua ortu_budi.
 */
class CatatanPerilakuApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    private function sebagai(string $username): static
    {
        $user = User::where('username', $username)->firstOrFail();
        $this->app['auth']->forgetGuards();

        return $this->withHeader('Authorization', 'Bearer '.$user->createToken('test')->plainTextToken);
    }

    private function budi(): Siswa
    {
        return Siswa::where('nama', 'Budi Santoso')->firstOrFail();
    }

    private function pelanggaran(string $nama): ViolationType
    {
        return ViolationType::where('name', $nama)->firstOrFail();
    }

    private function kirim(array $body, string $username = 'guru'): TestResponse
    {
        return $this->sebagai($username)->postJson("/api/guru/siswa/{$this->budi()->id_siswa}/catatan", [
            'isi_catatan' => 'Catatan perilaku Budi.',
            ...$body,
        ]);
    }

    // ==================== MASTER PELANGGARAN ====================

    public function test_daftar_jenis_pelanggaran_beserta_poin(): void
    {
        $res = $this->sebagai('guru')->getJson('/api/violation-types');

        $res->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonCount(count(ViolationTypeSeeder::DATA), 'data')
            ->assertJsonStructure(['data' => [['id', 'name', 'score_points', 'description']]]);

        $poin = array_column($res->json('data'), 'score_points');
        $urut = $poin;
        sort($urut);
        $this->assertSame($urut, $poin, 'diurutkan dari poin terkecil');
        $this->assertContains('Berkelahi / mengganggu teman', array_column($res->json('data'), 'name'));

        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => ''])->getJson('/api/violation-types')->assertUnauthorized();
    }

    public function test_seeder_pelanggaran_aman_dijalankan_ulang(): void
    {
        $this->seed(ViolationTypeSeeder::class);

        $this->assertSame(count(ViolationTypeSeeder::DATA), ViolationType::count());
    }

    // ==================== SIMPAN CATATAN ====================

    public function test_catatan_skors_menghitung_total_poin_dari_master_dan_menyimpan_rinciannya(): void
    {
        $terlambat = $this->pelanggaran('Terlambat masuk kelas');          // 5
        $berkelahi = $this->pelanggaran('Berkelahi / mengganggu teman');   // 25

        $res = $this->kirim([
            'kategori' => 'Perilaku',
            'behavior_type' => 'skors',
            'violation_ids' => [$berkelahi->id, $terlambat->id],
            'total_score' => 999, // dari klien -> diabaikan
        ]);

        $res->assertCreated()
            ->assertJsonPath('data.kategori', 'Perilaku')
            ->assertJsonPath('data.behavior_type', 'skors')
            ->assertJsonPath('data.total_score', 30)
            ->assertJsonPath('data.violations.0.name', 'Berkelahi / mengganggu teman')
            ->assertJsonPath('data.violations.0.points', 25)
            ->assertJsonPath('data.violations.1.name', 'Terlambat masuk kelas')
            ->assertJsonPath('data.violations.1.points', 5);

        $catatan = CatatanPenghubung::findOrFail($res->json('data.id_catatan'));
        $this->assertSame('skors', $catatan->behavior_type);
        $this->assertSame(30, $catatan->total_score);
        $this->assertDatabaseHas('student_note_violations', [
            'student_note_id' => $catatan->id_catatan,
            'violation_type_id' => $berkelahi->id,
            'points_recorded' => 25,
        ]);
        $this->assertSame(2, DB::table('student_note_violations')->where('student_note_id', $catatan->id_catatan)->count());
    }

    public function test_poin_tercatat_tidak_berubah_saat_bobot_master_diubah(): void
    {
        $hp = $this->pelanggaran('Menggunakan HP saat pelajaran'); // 10

        $id = $this->kirim([
            'kategori' => 'Perilaku',
            'behavior_type' => 'skors',
            'violation_ids' => [$hp->id],
        ])->assertCreated()->json('data.id_catatan');

        $hp->update(['score_points' => 50]);

        $this->sebagai('guru')->getJson("/api/catatan/{$id}")
            ->assertOk()
            ->assertJsonPath('data.total_score', 10)
            ->assertJsonPath('data.violations.0.points', 10);
    }

    public function test_catatan_perilaku_baik_tanpa_pelanggaran(): void
    {
        $this->kirim(['kategori' => 'Perilaku', 'behavior_type' => 'baik'])
            ->assertCreated()
            ->assertJsonPath('data.behavior_type', 'baik')
            ->assertJsonPath('data.total_score', 0)
            ->assertJsonPath('data.violations', []);
    }

    public function test_kategori_lain_tidak_memiliki_sub_kategori(): void
    {
        $this->kirim(['kategori' => 'Akademik'])
            ->assertCreated()
            ->assertJsonPath('data.behavior_type', null)
            ->assertJsonPath('data.total_score', 0)
            ->assertJsonPath('data.violations', []);
    }

    // ==================== VALIDASI ====================

    public function test_kategori_perilaku_wajib_memilih_baik_atau_skors(): void
    {
        $this->kirim(['kategori' => 'Perilaku'])
            ->assertUnprocessable()
            ->assertJsonPath('success', false)
            ->assertJsonPath('errors.behavior_type.0', 'Pilih sub-kategori perilaku: Baik atau Skors.');

        $this->kirim(['kategori' => 'Perilaku', 'behavior_type' => 'buruk'])
            ->assertUnprocessable()
            ->assertJsonPath('errors.behavior_type.0', 'Sub-kategori perilaku harus Baik atau Skors.');

        $this->assertSame(0, CatatanPenghubung::where('id_siswa', $this->budi()->id_siswa)->count());
    }

    public function test_skors_wajib_memilih_minimal_satu_pelanggaran_yang_valid(): void
    {
        $skors = ['kategori' => 'Perilaku', 'behavior_type' => 'skors'];
        $pesanWajib = 'Pilih minimal satu pelanggaran untuk catatan Skors.';

        $this->kirim($skors)->assertUnprocessable()->assertJsonPath('errors.violation_ids.0', $pesanWajib);
        $this->kirim([...$skors, 'violation_ids' => []])->assertUnprocessable()->assertJsonPath('errors.violation_ids.0', $pesanWajib);

        $this->kirim([...$skors, 'violation_ids' => [99999]])
            ->assertUnprocessable()
            ->assertJsonPath('errors', ['violation_ids.0' => ['Jenis pelanggaran yang dipilih tidak valid.']]);

        $id = $this->pelanggaran('Terlambat masuk kelas')->id;
        $this->kirim([...$skors, 'violation_ids' => [$id, $id]])
            ->assertUnprocessable()
            ->assertJsonPath('message', 'Pelanggaran yang sama tidak boleh dipilih dua kali.');

        $this->kirim([...$skors, 'violation_ids' => 'semua'])
            ->assertUnprocessable()
            ->assertJsonPath('errors.violation_ids.0', 'Daftar pelanggaran tidak valid.');

        $this->assertSame(0, CatatanPenghubung::where('id_siswa', $this->budi()->id_siswa)->count());
        $this->assertSame(0, DB::table('student_note_violations')->count());
    }

    public function test_sisa_pilihan_perilaku_dari_kategori_lain_ditolak(): void
    {
        $id = $this->pelanggaran('Terlambat masuk kelas')->id;

        $this->kirim(['kategori' => 'Akademik', 'behavior_type' => 'skors', 'violation_ids' => [$id]])
            ->assertUnprocessable()
            ->assertJsonPath('errors.behavior_type.0', 'Sub-kategori perilaku hanya boleh diisi untuk kategori Perilaku.');

        $this->kirim(['kategori' => 'Perilaku', 'behavior_type' => 'baik', 'violation_ids' => [$id]])
            ->assertUnprocessable()
            ->assertJsonPath('errors.violation_ids.0', 'Daftar pelanggaran hanya boleh diisi untuk perilaku Skors.');

        $this->assertSame(0, CatatanPenghubung::where('id_siswa', $this->budi()->id_siswa)->count());
    }

    public function test_aturan_yang_sama_berlaku_di_endpoint_catatan_umum(): void
    {
        $budi = $this->budi();

        $this->sebagai('guru')->postJson('/api/catatan', [
            'id_siswa' => $budi->id_siswa,
            'kategori' => 'Perilaku',
            'isi_catatan' => 'Tanpa sub-kategori',
        ])->assertUnprocessable()->assertJsonPath('errors.behavior_type.0', 'Pilih sub-kategori perilaku: Baik atau Skors.');

        $merusak = $this->pelanggaran('Merusak fasilitas sekolah'); // 30
        $this->sebagai('guru')->postJson('/api/catatan', [
            'id_siswa' => $budi->id_siswa,
            'kategori' => 'Perilaku',
            'behavior_type' => 'skors',
            'violation_ids' => [$merusak->id],
            'isi_catatan' => 'Mencoret meja kelas.',
        ])->assertCreated()
            ->assertJsonPath('data.total_score', 30)
            ->assertJsonPath('data.violations.0.name', 'Merusak fasilitas sekolah');
    }

    // ==================== TAMPILAN UNTUK ORANG TUA ====================

    public function test_orang_tua_melihat_status_perilaku_dan_rincian_poin(): void
    {
        $bolos = $this->pelanggaran('Membolos / meninggalkan kelas tanpa izin'); // 15

        $id = $this->kirim([
            'kategori' => 'Perilaku',
            'behavior_type' => 'skors',
            'violation_ids' => [$bolos->id],
        ])->assertCreated()->json('data.id_catatan');

        $this->sebagai('ortu_budi')->getJson("/api/catatan/{$id}")
            ->assertOk()
            ->assertJsonPath('data.behavior_type', 'skors')
            ->assertJsonPath('data.total_score', 15)
            ->assertJsonPath('data.violations.0.name', 'Membolos / meninggalkan kelas tanpa izin');

        $daftar = $this->sebagai('ortu_budi')->getJson('/api/catatan?hanya_induk=1')->assertOk()->json('data');
        $catatan = collect($daftar)->firstWhere('id_catatan', $id);
        $this->assertSame(15, $catatan['total_score']);
        $this->assertCount(1, $catatan['violations']);
    }

    public function test_menghapus_catatan_ikut_menghapus_rincian_pelanggaran(): void
    {
        $id = $this->kirim([
            'kategori' => 'Perilaku',
            'behavior_type' => 'skors',
            'violation_ids' => [$this->pelanggaran('Terlambat masuk kelas')->id],
        ])->assertCreated()->json('data.id_catatan');

        CatatanPenghubung::findOrFail($id)->delete();

        $this->assertSame(0, DB::table('student_note_violations')->where('student_note_id', $id)->count());
    }
}
