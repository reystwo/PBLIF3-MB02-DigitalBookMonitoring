<?php

namespace App\Http\Requests\Announcement;

use App\Models\Announcement;
use Illuminate\Validation\Rule;

/**
 * Mendukung PUT (semua field) maupun PATCH (sebagian field). Dari Flutter,
 * multipart dikirim sebagai POST + _method=PUT karena PHP tidak membaca
 * body multipart pada request PUT.
 */
class UpdateAnnouncementRequest extends AnnouncementRequest
{
    protected function abilityPolicy(): array
    {
        return ['update', $this->route('announcement')];
    }

    public function rules(): array
    {
        return [
            'title' => ['sometimes', 'required', 'string', 'max:'.Announcement::MAKS_JUDUL],
            'content' => ['sometimes', 'required', 'string', 'max:'.Announcement::MAKS_ISI],
            // String kosong dari multipart diubah menjadi null oleh middleware = semua kelas
            'class_id' => ['sometimes', ...$this->aturanKelas()],
            'priority' => ['sometimes', 'required', Rule::in(Announcement::PRIORITIES)],
            'attachment' => $this->aturanLampiran(),
            'remove_attachment' => ['sometimes', 'boolean'],
        ];
    }
}
