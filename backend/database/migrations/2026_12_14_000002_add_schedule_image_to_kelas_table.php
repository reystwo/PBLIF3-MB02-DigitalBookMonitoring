<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Gambar jadwal pelajaran per kelas (tabel `kelas` = "classes" pada spesifikasi).
 * Berisi path relatif pada disk `public`, mis. schedules/abc123.png.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('kelas', function (Blueprint $table) {
            $table->string('schedule_image_path')->nullable()->after('id_wali_guru');
        });
    }

    public function down(): void
    {
        Schema::table('kelas', function (Blueprint $table) {
            $table->dropColumn('schedule_image_path');
        });
    }
};
