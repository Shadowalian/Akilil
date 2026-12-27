{{-- Every Akilil email (see App\Notifications\Messages\AkililMail).
     Email HTML: tables and inline styles, because mail apps ignore most CSS.
     Colours are the apps' (design_tokens.dart). It must still read well with
     pictures blocked, so every word that matters is text, not picture. --}}
@php
    $font = "Nunito,'Noto Sans Ethiopic','Segoe UI',Roboto,Helvetica,Arial,sans-serif";
    $urgent = $level === 'error';
    [$blue, $deep, $pale] = $urgent ? ['#C2352A', '#7A1C14', '#FCE8E5'] : ['#1259C9', '#0B3C8C', '#E5EEFC'];
    $ground = ['dawn' => '#4F69BE', 'day' => '#1A66D6', 'night' => '#050B1F'][$scene] ?? '#2B2A72';
    $text = "font-family:{$font};font-weight:500;color:#46566B";
@endphp
<!DOCTYPE html>
<html lang="{{ app()->getLocale() }}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light">
<meta name="supported-color-schemes" content="light">
<meta name="format-detection" content="telephone=no">
<title>{{ $subject }}</title>
<style>
@font-face{font-family:Nunito;font-weight:500;src:url({{ $site }}/fonts/Nunito-Medium.ttf)}
@font-face{font-family:Nunito;font-weight:700;src:url({{ $site }}/fonts/Nunito-Bold.ttf)}
@font-face{font-family:Nunito;font-weight:900;src:url({{ $site }}/fonts/Nunito-Black.ttf)}
@media (max-width:520px){.pad{padding-left:24px!important;padding-right:24px!important}.out{padding:0!important}.box{border-radius:0!important}.h1{font-size:27px!important}.big{font-size:34px!important}}
</style>
</head>
<body style="margin:0;padding:0;background:#F2F5F8;-webkit-text-size-adjust:100%">
<div style="display:none;max-height:0;overflow:hidden;opacity:0">{{ $introLines[0] ?? $title }}{{ $card ? ' '.$card['label'].', '.$card['value'].'.' : '' }}{!! str_repeat('&#8199;&#847; ', 40) !!}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#F2F5F8">
<tr><td class="out" align="center" style="padding:32px 12px">
<table role="presentation" class="box" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#FFFFFF" style="max-width:600px;background:#FFFFFF;border-radius:28px;overflow:hidden">

@if ($urgent)
<tr><td class="pad" bgcolor="{{ $blue }}" style="background:{{ $blue }};padding:20px 48px;font-family:{{ $font }};font-size:20px;line-height:28px;font-weight:900;color:#FFFFFF">Akilil</td></tr>
@else
<tr><td bgcolor="{{ $ground }}" style="background:{{ $ground }};line-height:0">
<img src="{{ $site }}/brand/email-header-{{ $scene }}.jpg" width="600" alt="Akilil" style="display:block;width:100%;height:auto;border:0;color:#FFFFFF;font:900 30px/80px {{ $font }};text-align:center">
</td></tr>
@endif

<tr><td class="pad" style="padding:36px 48px 0;{{ $text }}">
<p style="margin:0 0 6px;font-size:17px;line-height:26px;font-weight:700;color:{{ $blue }}">{{ $greeting }}</p>
@if ($title)<h1 class="h1" style="margin:0 0 12px;font-size:32px;line-height:1.2;font-weight:900;color:#0E1B2E">{{ $title }}</h1>@endif
@foreach ($introLines as $line)
<p style="margin:0 0 {{ $loop->last ? 0 : 12 }}px;font-size:17px;line-height:27px">{!! nl2br(e($line)) !!}</p>
@endforeach
</td></tr>

@if ($card)
<tr><td class="pad" style="padding:24px 48px 0">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="{{ $pale }}" style="background:{{ $pale }};border-radius:20px"><tr>
<td align="center" style="padding:20px 16px 18px;font-family:{{ $font }}">
<p style="margin:0 0 4px;font-size:16px;line-height:23px;font-weight:700;color:{{ $deep }}">{{ $card['label'] }}</p>
<p class="big" style="margin:0;font-size:40px;line-height:48px;font-weight:900;color:#0E1B2E">{{ $card['value'] }}</p>
@if ($card['below'])<p style="margin:4px 0 0;font-size:14px;line-height:21px;font-weight:500;color:#46566B">{{ $card['below'] }}</p>@endif
</td></tr></table>
</td></tr>
@endif

@if ($facts)
<tr><td class="pad" style="padding:24px 48px 0">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="{{ $pale }}" style="background:{{ $pale }};border-radius:20px">
<tr><td colspan="2" style="height:12px;line-height:12px;font-size:0">&nbsp;</td></tr>
@foreach ($facts as $label => $value)
<tr><td valign="top" style="padding:7px 12px 7px 22px;font-family:{{ $font }};font-size:15px;line-height:23px;font-weight:700;color:{{ $deep }}">{{ $label }}</td>
<td valign="top" style="padding:7px 22px 7px 0;font-family:{{ $font }};font-size:16px;line-height:23px;font-weight:700;color:#0E1B2E;word-break:break-word">{{ $value }}</td></tr>
@endforeach
<tr><td colspan="2" style="height:12px;line-height:12px;font-size:0">&nbsp;</td></tr>
</table>
</td></tr>
@endif

@isset($actionText)
<tr><td class="pad" style="padding:28px 48px 0">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr>
<td align="center" bgcolor="{{ $blue }}" style="background:{{ $blue }};border-radius:18px;border-bottom:5px solid {{ $deep }}">
<a href="{{ $actionUrl }}" style="display:block;padding:19px 20px 17px;font-family:{{ $font }};font-size:19px;line-height:24px;font-weight:700;color:#FFFFFF;text-decoration:none">{{ $actionText }}</a>
</td></tr></table>
</td></tr>
@endisset

@if ($code)
<tr><td class="pad" style="padding:24px 48px 0">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="{{ $pale }}" style="background:{{ $pale }};border-radius:20px"><tr>
<td align="center" style="padding:20px 16px 18px;font-family:{{ $font }}">
<p style="margin:0 0 6px;font-size:15px;line-height:22px;font-weight:700;color:{{ $deep }}">{{ $code['label'] }}</p>
@if (strlen($code['code']) <= 8)
<p class="big" style="margin:0;padding-left:8px;font-size:40px;line-height:48px;font-weight:900;letter-spacing:8px;color:#0E1B2E">{{ $code['code'] }}</p>
@else
<p style="margin:0;font-size:18px;line-height:27px;font-weight:700;color:#0E1B2E;word-break:break-all">{{ $code['code'] }}</p>
@endif
</td></tr></table>
</td></tr>
@endif

@if ($note)
<tr><td class="pad" style="padding:14px 48px 0;{{ $text }};font-size:14px;line-height:21px;color:#5C6B80;text-align:center">{{ $note }}</td></tr>
@endif

@foreach ($outroLines as $line)
<tr><td class="pad" style="padding:22px 48px 0;{{ $text }};font-size:16px;line-height:25px">{!! nl2br(e($line)) !!}</td></tr>
@endforeach

@if ($aside)
<tr><td class="pad" style="padding:28px 48px 0">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0"><tr>
<td style="border-top:2px solid #E6EBF1;padding-top:22px;{{ $text }};font-size:15px;line-height:23px">
<strong style="font-weight:700;color:#0E1B2E">{{ $aside['question'] }}</strong><br>{{ $aside['answer'] }}
</td></tr></table>
</td></tr>
@endif
<tr><td style="height:38px;line-height:38px;font-size:0">&nbsp;</td></tr>
</table>

<p style="margin:22px 0 8px;font-family:{{ $font }};font-size:13px;line-height:20px;font-weight:500;color:#5C6B80;text-align:center">Akilil · {{ __('Addis Ababa, Ethiopia') }}</p>
</td></tr></table>
</body>
</html>
