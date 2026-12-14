<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * Pengumuman dari Guru untuk Orang Tua.
 * class_id NULL = pengumuman global (semua kelas).
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::create('announcements', function (Blueprint $table) {
            $table->id();
            $table->foreignId('teacher_id')->constrained('guru', 'id_guru')->cascadeOnDelete();
            // Cascade (bukan set null): bila kelas dihapus, pengumumannya ikut terhapus
            // agar tidak berubah diam-diam menjadi pengumuman global untuk semua kelas.
            $table->foreignId('class_id')->nullable()->constrained('kelas', 'id_kelas')->cascadeOnDelete();
            $table->string('title', 150);
            $table->text('content');
            $table->string('priority', 20)->default('normal'); // 'normal', 'important'
            $table->string('attachment_path')->nullable();
            // Nama asli & ukuran (byte) file lampiran untuk ditampilkan di aplikasi
            $table->string('attachment_name')->nullable();
            $table->unsignedInteger('attachment_size')->nullable();
            $table->timestamp('published_at')->nullable();
            $table->timestamps();

            $table->index(['class_id', 'published_at']);
            $table->index(['teacher_id', 'published_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('announcements');
    }
};
