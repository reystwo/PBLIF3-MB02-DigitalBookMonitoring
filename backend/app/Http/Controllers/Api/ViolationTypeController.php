<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Resources\ViolationTypeResource;
use App\Models\ViolationType;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * Master jenis pelanggaran untuk form catatan Perilaku -> Skors.
 */
class ViolationTypeController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $daftar = ViolationType::query()
            ->orderBy('score_points')
            ->orderBy('name')
            ->get();

        return response()->json([
            'success' => true,
            'message' => 'Daftar jenis pelanggaran berhasil dimuat',
            'data' => ViolationTypeResource::collection($daftar)->resolve($request),
        ], 200);
    }
}
