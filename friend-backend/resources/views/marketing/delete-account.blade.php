@extends('marketing.layout')

@section('title', 'Delete your account')
@section('description', 'Delete your Akilil account and personal data from the website, without the app.')

@section('content')

    <section class="mx-auto max-w-3xl px-5 pt-16 sm:px-8 sm:pt-24">
        <span class="friend-pill">Akilil and Akilil Pro</span>
        <h1 class="mt-6 font-display text-display-md sm:text-display-lg">Delete your account</h1>
        <p class="mt-5 text-body-lg text-friend-text-secondary">
            You can delete your account here, or in the app under Profile or Settings.
            Deletion removes your journal, moods, messages, safety plan and profile.
            We keep only the payment records the law requires, with your name and contact details removed.
            This cannot be undone.
        </p>
    </section>

    <section class="mx-auto mt-10 max-w-3xl px-5 pb-4 sm:px-8">
        <div class="friend-card">
            @if (session('status'))
                <p class="text-body-md text-friend-text-secondary">{{ session('status') }}</p>
            @else
                @if ($errors->any())
                    <div class="mb-6 rounded-friend-sm border border-friend-error bg-friend-error-bg p-4">
                        <p class="text-body-md font-medium text-friend-error">Please check the details below.</p>
                    </div>
                @endif

                <form method="POST" action="{{ route('delete-account.submit') }}" class="space-y-5">
                    @csrf
                    <div>
                        <label for="email" class="friend-label">Account email</label>
                        <input id="email" name="email" type="email" required autocomplete="email"
                               value="{{ old('email') }}"
                               class="friend-input @error('email') friend-input--invalid @enderror">
                        @error('email')
                            <p class="mt-1.5 text-body-sm text-friend-error">{{ $message }}</p>
                        @enderror
                    </div>
                    <div>
                        <label for="password" class="friend-label">Password</label>
                        <input id="password" name="password" type="password" required autocomplete="current-password"
                               class="friend-input @error('password') friend-input--invalid @enderror">
                        @error('password')
                            <p class="mt-1.5 text-body-sm text-friend-error">{{ $message }}</p>
                        @enderror
                    </div>
                    <div>
                        <label for="code" class="friend-label">Authenticator code, if you use two-step sign-in</label>
                        <input id="code" name="code" type="text" inputmode="numeric" autocomplete="one-time-code"
                               class="friend-input @error('code') friend-input--invalid @enderror">
                        @error('code')
                            <p class="mt-1.5 text-body-sm text-friend-error">{{ $message }}</p>
                        @enderror
                    </div>
                    <label class="flex items-start gap-3 text-body-md text-friend-text-secondary">
                        <input type="checkbox" name="confirm" value="1" required class="mt-1">
                        <span>I understand this permanently deletes my Akilil account and personal data.</span>
                    </label>
                    @error('confirm')
                        <p class="text-body-sm text-friend-error">{{ $message }}</p>
                    @enderror
                    <button type="submit" class="friend-btn">Delete my account</button>
                </form>
            @endif
        </div>
    </section>

@endsection
