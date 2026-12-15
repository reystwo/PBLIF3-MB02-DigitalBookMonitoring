<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Pelanggaran yang dipilih pada satu catatan skors. points_recorded menyimpan
 * poin saat catatan dibuat, sehingga riwayat tidak berubah bila bobot master diubah.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('student_note_violations', function (Blueprint $table) {
            $table->id();
            $table->foreignId('student_note_id')
                ->constrained('catatan_penghubung', 'id_catatan')
                ->cascadeOnDelete();
            // Jenis pelanggaran yang sudah dipakai di riwayat tidak boleh dihapus
            $table->foreignId('violation_type_id')
                ->constrained('violation_types')
                ->restrictOnDelete();
            $table->unsignedSmallInteger('points_recorded');

            $table->unique(['student_note_id', 'violation_type_id']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('student_note_violations');
    }
};
