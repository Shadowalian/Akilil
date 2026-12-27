<!doctype html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="robots" content="noindex">
    <title>@yield('title')</title>
    <style>
        body { margin: 0; background: #FFF8EE; color: #1F2A37; font: 16px/1.5 system-ui, sans-serif; }
        main { max-width: 420px; margin: 0 auto; padding: 32px 20px; }
        .notice { background: #FEF3C7; border: 1px solid #FBBF24; border-radius: 12px; padding: 12px 16px; font-weight: 600; }
        h1 { font-size: 22px; margin: 28px 0 4px; }
        .amount { font-size: 34px; font-weight: 700; margin: 0 0 24px; }
        button { display: block; width: 100%; min-height: 52px; margin-top: 12px; border-radius: 12px; border: 1px solid #CC4A0A;
                 background: #CC4A0A; color: #fff; font: inherit; font-weight: 600; }
        button.secondary { background: transparent; color: #CC4A0A; }
    </style>
</head>
<body><main>@yield('content')</main></body>
</html>
