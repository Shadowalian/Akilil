<?php

namespace App\Http\Controllers\Web;

use App\Http\Controllers\Controller;
use App\Models\User;
use App\Services\AccountDeletionService;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Validation\ValidationException;
use Illuminate\View\View;

class AccountDeletionController extends Controller
{
    public function show(): View
    {
        return view('marketing.delete-account');
    }

    public function destroy(Request $request, AccountDeletionService $deletion): RedirectResponse
    {
        $data = $request->validate([
            'email' => ['required', 'email'],
            'password' => ['required', 'string'],
            'code' => ['nullable', 'string', 'max:16'],
            'confirm' => ['accepted'],
        ]);

        $user = User::query()->where('email', $data['email'])->first();
        if (! $user || ! Hash::check($data['password'], $user->password)) {
            throw ValidationException::withMessages([
                'email' => ['Those details do not match an Akilil account.'],
            ]);
        }

        $deletion->delete($user, $data['password'], $data['code'] ?? null);

        return redirect()
            ->route('delete-account')
            ->with('status', 'Your Akilil account and personal data have been deleted.');
    }
}
