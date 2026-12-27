<?php

namespace App\Http\Requests\Api\Availability;

use Illuminate\Foundation\Http\FormRequest;

class AvailableSlotsRequest extends FormRequest
{
    public function authorize(): bool { return true; }

    public function rules(): array
    {
        return [
            'date'             => ['required', 'date'],
            'timezone'         => ['nullable', 'string', 'max:64', new \App\Rules\TimezoneOrOffset()],
            'duration_minutes' => ['nullable', 'integer', 'min:15', 'max:240'],
            // Several days in one answer; "limit" stops once there are enough times.
            'days'             => ['nullable', 'integer', 'min:1', 'max:31'],
            'limit'            => ['nullable', 'integer', 'min:1', 'max:200'],
        ];
    }
}