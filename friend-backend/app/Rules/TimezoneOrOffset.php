<?php

namespace App\Rules;

use Closure;
use Illuminate\Contracts\Validation\ValidationRule;

/**
 * A time zone name ("Africa/Addis_Ababa") or a UTC offset ("+03:00",
 * "-05:30"). The apps send the phone's offset so each person sees times
 * on their own clock; both forms work with Carbon.
 */
class TimezoneOrOffset implements ValidationRule
{
    public function validate(string $attribute, mixed $value, Closure $fail): void
    {
        if (! is_string($value)) {
            $fail('Choose a valid time zone.');

            return;
        }
        if (preg_match('/^[+-](0\d|1[0-4]):[0-5]\d$/', $value)) {
            return;
        }
        if (in_array($value, \DateTimeZone::listIdentifiers(\DateTimeZone::ALL_WITH_BC), true) || $value === 'UTC') {
            return;
        }
        $fail('Choose a valid time zone.');
    }
}
