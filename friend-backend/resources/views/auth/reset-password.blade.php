{{-- The page behind the button in the reset email. Self-contained and quick
     on a slow phone; looks like the apps' sign-in screen. --}}
<!DOCTYPE html>
<html lang="{{ app()->getLocale() }}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex">
<meta name="theme-color" content="#2B2A72">
<title>{{ __('Choose a new password') }} · Akilil</title>
<link rel="icon" href="/brand/akilil-mark.svg">
<style>
@font-face{font-family:Nunito;font-weight:500;font-display:swap;src:url(/fonts/Nunito-Medium.ttf)}
@font-face{font-family:Nunito;font-weight:700;font-display:swap;src:url(/fonts/Nunito-Bold.ttf)}
@font-face{font-family:Nunito;font-weight:900;font-display:swap;src:url(/fonts/Nunito-Black.ttf)}
@font-face{font-family:Ethiopic;font-weight:500;font-display:swap;src:url(/fonts/NotoSansEthiopic-Regular.ttf);unicode-range:U+1200-139F}
@font-face{font-family:Ethiopic;font-weight:700 900;font-display:swap;src:url(/fonts/NotoSansEthiopic-SemiBold.ttf);unicode-range:U+1200-139F}
*{box-sizing:border-box}
body{margin:0;background:#F2F5F8;color:#0E1B2E;font:500 17px/1.55 Nunito,Ethiopic,system-ui,sans-serif}
main{max-width:520px;margin:0 auto;background:#fff;overflow:hidden;min-height:100vh}
@media(min-width:560px){main{margin:40px auto;min-height:0;border-radius:28px}}
img{display:block;width:100%;height:auto;aspect-ratio:1200/640;background:#2B2A72}
.in{padding:28px 24px 40px}
@media(min-width:560px){.in{padding:32px 44px 44px}}
h1{margin:0 0 8px;font-size:29px;line-height:1.2;font-weight:900}
p{margin:0;color:#46566B}
b{color:#0E1B2E;overflow-wrap:anywhere}
label{display:block;margin:26px 0 8px;font-size:15px;font-weight:700}
.field{position:relative}
input{width:100%;height:60px;padding:0 18px;border:2px solid #CBD5E1;border-radius:18px;background:#fff;color:inherit;font:inherit;font-size:18px}
input:focus{outline:none;border-color:#1259C9}
.field [type=password],.field [type=text]{padding-right:88px}
.eye{position:absolute;right:6px;top:6px;height:48px;padding:0 14px;border:0;border-radius:14px;background:none;color:#1259C9;font:inherit;font-size:15px;font-weight:700;cursor:pointer}
.eye:focus-visible,.go:focus-visible{outline:3px solid #FFC21A;outline-offset:2px}
ul{list-style:none;margin:14px 0 0;padding:0;font-size:15px;color:#5C6B80}
li{display:flex;align-items:center;gap:10px;padding:3px 0}
li::before{content:"";flex:none;width:20px;height:20px;border-radius:50%;background:#E5EBF2}
li.ok{color:#14774F;font-weight:700}
li.ok::before{background:#14774F url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'%3E%3Cpath d='M5.5 10.5l3 3 6-6.5' fill='none' stroke='%23fff' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E")}
.go{display:block;width:100%;margin-top:26px;padding:17px 20px 15px;border:0;border-bottom:5px solid #0B3C8C;border-radius:18px;background:#1259C9;color:#fff;font:inherit;font-size:19px;line-height:26px;font-weight:700;text-align:center;text-decoration:none;cursor:pointer}
.go:active{transform:translateY(2px);border-bottom-width:3px}
.err{margin-top:16px;padding:13px 16px;border-radius:16px;background:#FCE8E5;color:#7A1C14;font-size:15px;font-weight:700}
</style>
</head>
<body>
<main>
<img src="/brand/email-header-dusk.jpg" alt="Akilil">
<div class="in">
@if ($step === 'form')
    <h1>{{ __('Choose a new password') }}</h1>
    <p>{{ __('For') }} <b>{{ $email }}</b></p>
    <form method="post" action="/reset-password">
        <input type="hidden" name="t" value="{{ request('t') }}">
        <input type="hidden" name="lang" value="{{ app()->getLocale() }}">
        <label for="pw">{{ __('New password') }}</label>
        <div class="field">
            <input id="pw" name="password" type="password" autocomplete="new-password" autocapitalize="none" spellcheck="false" required autofocus aria-describedby="rules">
            <button class="eye" type="button" id="eye" data-show="{{ __('Show') }}" data-hide="{{ __('Hide') }}">{{ __('Show') }}</button>
        </div>
        <ul id="rules">
            <li data-re=".{8}">{{ __('At least 8 characters') }}</li>
            <li data-re="(?=.*\p{Ll}).*\p{Lu}">{{ __('A small and a capital letter') }}</li>
            <li data-re="\p{N}">{{ __('A number') }}</li>
        </ul>
        @if ($error)<div class="err" role="alert">{{ __('That password is not strong enough yet. It needs all three.') }}</div>@endif
        <button class="go">{{ __('Save my new password') }}</button>
    </form>
    <script>
        const pw = document.getElementById('pw'), eye = document.getElementById('eye');
        const check = () => document.querySelectorAll('[data-re]').forEach(li => li.classList.toggle('ok', new RegExp(li.dataset.re, 'u').test(pw.value)));
        pw.addEventListener('input', check); check();
        eye.onclick = () => { const show = pw.type === 'password'; pw.type = show ? 'text' : 'password'; eye.textContent = show ? eye.dataset.hide : eye.dataset.show; pw.focus(); };
    </script>
@elseif ($step === 'done')
    <h1>{{ __('Your password is changed') }}</h1>
    <p>{{ __('Open the Akilil app on your phone and sign in with it, or carry on here.') }}</p>
    <a class="go" href="{{ $signIn }}">{{ __('Sign in on the web') }}</a>
@elseif ($step === 'sent')
    <h1>{{ __('Check your email') }}</h1>
    <p>{{ __('If that address has an account, a new link is on its way. It works for 15 minutes.') }}</p>
@else
    <h1>{{ __('This link has run out') }}</h1>
    <p>{{ __('Links work once, for 15 minutes. Tell us your email and we will send a new one.') }}</p>
    <form method="post" action="/reset-password/new">
        <input type="hidden" name="lang" value="{{ app()->getLocale() }}">
        <label for="em">{{ __('Email') }}</label>
        <input id="em" name="email" type="email" autocomplete="email" required>
        @if ($error)<div class="err" role="alert">{{ __('Check the email address and try again.') }}</div>@endif
        <button class="go">{{ __('Send a new link') }}</button>
    </form>
@endif
</div>
</main>
</body>
</html>
