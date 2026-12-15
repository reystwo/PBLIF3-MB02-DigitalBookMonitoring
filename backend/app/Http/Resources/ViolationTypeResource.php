<?php

namespace App\Http\Resources;

use App\Models\ViolationType;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin ViolationType
 */
class ViolationTypeResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'name' => $this->name,
            'score_points' => (int) $this->score_points,
            'description' => $this->description,
        ];
    }
}
