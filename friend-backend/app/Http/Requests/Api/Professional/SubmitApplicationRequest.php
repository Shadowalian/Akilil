<?php

namespace App\Http\Requests\Api\Professional;

use App\Services\ProfessionalApplication;
use Illuminate\Foundation\Http\FormRequest;

class SubmitApplicationRequest extends FormRequest
{
    public function authorize(): bool { return $this->user()?->role === 'professional'; }

    public function rules(): array
    {
        $min = 'min:'.ProfessionalApplication::MIN_TEXT;

        return [
            'category'           => ['required', 'string', 'exists:categories,slug'],
            'experience_years'   => ['required', 'integer', 'min:1', 'max:70'],
            'experience_summary' => ['required', 'string', $min, 'max:3000'],
            'bio'                => ['required', 'string', $min, 'max:2000'],
            'phone'              => ['required', 'string', 'max:32', 'regex:/^\+?[0-9][0-9 ()\-]{7,}$/'],
        ];
    }
}
