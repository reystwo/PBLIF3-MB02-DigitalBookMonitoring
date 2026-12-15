<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Sub-kategori perilaku pada catatan (tabel `catatan_penghubung` = "student_notes").
 * behavior_type hanya terisi ('baik' / 'skors') bila kategori = Perilaku;
 * total_score = jumlah poin pelanggaran yang tercatat pada catatan skors.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('catatan_penghubung', function (Blueprint $table) {
            $table->string('behavior_type', 10)->nullable()->after('kategori');
            $table->unsignedInteger('total_score')->default(0)->after('behavior_type');
        });
    }

    public function down(): void
    {
        Schema::table('catatan_penghubung', function (Blueprint $table) {
            $table->dropColumn(['behavior_type', 'total_score']);
        });
    }
};
