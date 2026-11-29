<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Admins can pause sign-ups from Platform settings. Runs before validation
 * so a closed door answers the same way whatever the form contains.
 */
class EnsureSignupsOpen
{
    public function handle(Request $request, Closure $next, string $kind = 'clients'): Response
    {
        if ($kind === 'professionals' && ! config('akilil.professional_signups_open')) {
            abort(503, 'Professional applications are paused for now. Please try again later.');
        }
        if ($kind === 'clients' && ! config('akilil.registrations_open')) {
            abort(503, 'New sign-ups are paused for now. Please try again later.');
        }

        return $next($request);
    }
}
