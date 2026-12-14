<?php

namespace App\Providers;

use Illuminate\Foundation\Console\ServeCommand;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register any application services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap any application services.
     */
    public function boot(): void
    {
        // `php artisan serve` hanya meneruskan env tertentu ke proses `php -S`.
        // Di Windows, tanpa TEMP/TMP PHP memakai C:\Windows sebagai folder sementara
        // (tidak bisa ditulis), sehingga setiap upload file (mis. lampiran pengumuman)
        // gagal dengan "File upload error - unable to create a temporary file".
        if ($this->app->runningInConsole()) {
            ServeCommand::$passthroughVariables = array_values(array_unique([
                ...ServeCommand::$passthroughVariables,
                'TEMP',
                'TMP',
            ]));
        }
    }
}
