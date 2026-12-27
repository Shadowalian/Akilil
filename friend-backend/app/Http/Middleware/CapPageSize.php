<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/** Nobody can ask for a page of 1,000,000 rows (or of zero). */
class CapPageSize
{
    public function handle(Request $request, Closure $next): Response
    {
        if ($request->query->has('per_page')) {
            $request->query->set('per_page', (string) max(1, min(100, (int) $request->query('per_page'))));
        }

        return $next($request);
    }
}
