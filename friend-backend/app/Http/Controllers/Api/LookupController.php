<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Category;
use App\Models\Language;
use App\Models\Specialty;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Cache;

/**
 * Reference data the apps need to render pickers (categories, specialties,
 * languages). Read-only, seeded by the admin side.
 */
class LookupController extends Controller
{
    /**
     * GET /api/categories
     */
    public function categories(): JsonResponse
    {
        // Everyone's home screen shows these counts, so count once a minute.
        $data = Cache::remember('lookup:categories', 60, fn () => Category::where('is_active', true)->orderBy('sort_order')
            ->withCount(['professionalProfiles as professionals_count' => fn ($q) => $q->approved()->accepting()])->get()
            ->map(fn ($c) => ['id' => $c->id, 'slug' => $c->slug, 'name' => $c->name, 'professionals_count' => (int) $c->professionals_count])
            ->all());

        return response()->json(['data' => $data]);
    }

    /**
     * GET /api/specialties
     */
    public function specialties(): JsonResponse
    {
        $specialties = Specialty::orderBy('name')->get();

        return response()->json([
            'data' => $specialties->map(fn ($s) => [
                'id'          => $s->id,
                'slug'        => $s->slug,
                'name'        => $s->name,
                'category_id' => $s->category_id,
            ]),
        ]);
    }

    /**
     * GET /api/languages
     */
    public function languages(): JsonResponse
    {
        $languages = Language::orderBy('name')->get();

        return response()->json([
            'data' => $languages->map(fn ($l) => [
                'id'   => $l->id,
                'code' => $l->code,
                'name' => $l->name,
            ]),
        ]);
    }
}
