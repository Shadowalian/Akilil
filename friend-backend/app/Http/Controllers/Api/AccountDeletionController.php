<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\AccountDeletionService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AccountDeletionController extends Controller
{
    public function __invoke(Request $request, AccountDeletionService $deletion): JsonResponse
    {
        $data = $request->validate([
            'password' => ['required', 'string'],
            'code' => ['nullable', 'string', 'max:16'],
        ]);

        $deletion->delete($request->user(), $data['password'], $data['code'] ?? null);

        return response()->json([
            'message' => 'Your account and personal data have been deleted.',
        ]);
    }
}
