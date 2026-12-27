<?php

return [

    /*
    |--------------------------------------------------------------------------
    | Third Party Services
    |--------------------------------------------------------------------------
    |
    | This file is for storing the credentials for third party services such
    | as Mailgun, Postmark, AWS and more. This file provides the de facto
    | location for this type of information, allowing packages to have
    | a conventional file to locate the various service credentials.
    |
    */

    'postmark' => [
        'token' => env('POSTMARK_TOKEN'),
    ],

    'ses' => [
        'key' => env('AWS_ACCESS_KEY_ID'),
        'secret' => env('AWS_SECRET_ACCESS_KEY'),
        'region' => env('AWS_DEFAULT_REGION', 'us-east-1'),
    ],

    'resend' => [
        'key' => env('RESEND_KEY'),
    ],

    'slack' => [
        'notifications' => [
            'bot_user_oauth_token' => env('SLACK_BOT_USER_OAUTH_TOKEN'),
            'channel' => env('SLACK_BOT_USER_DEFAULT_CHANNEL'),
        ],
    ],

    // Email through Brevo's web API (MAIL_MAILER=brevo).
    'brevo' => [
        'key' => env('BREVO_API_KEY', ''),
    ],

    // Phone notifications. One Firebase project serves Android and iPhone.
    // Path to its service account file, absolute or relative to the app root.
    'fcm' => [
        'service_account' => env('FCM_SERVICE_ACCOUNT_JSON_PATH', ''),
    ],

    // Chapa. Use the CHAPA_TEST_… key while testing and the live key only
    // together with PAYMENTS_MODE=live.
    'chapa' => [
        'secret' => env('CHAPA_SECRET_KEY', ''),
        'webhook_secret' => env('CHAPA_WEBHOOK_SECRET', ''),
    ],

    // Card payments. Leave empty until a provider is live: production then
    // refuses payments rather than faking them.
    'stripe' => [
        'key' => env('STRIPE_KEY', ''),
        'secret' => env('STRIPE_SECRET', ''),
        'webhook_secret' => env('STRIPE_WEBHOOK_SECRET', ''),
    ],

];
