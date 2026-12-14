<?php

namespace App\Http\Requests\Announcement;

use App\Models\Announcement;
use Illuminate\Validation\Rule;

class StoreAnnouncementRequest extends AnnouncementRequest
{
    protected function abilityPolicy(): array
    {
        return ['create', Announcement::class];
    }

    public function rules(): array
    {
        return [
            'title' => ['required', 'string', 'max:'.Announcement::MAKS_JUDUL],
            'content' => ['required', 'string', 'max:'.Announcement::MAKS_ISI],
            'class_id' => $this->aturanKelas(),
            'priority' => ['nullable', Rule::in(Announcement::PRIORITIES)],
            'attachment' => $this->aturanLampiran(),
        ];
    }
}
