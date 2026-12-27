<?php

/**
 * Akilil Meet — self-hosted conference (branded; no public Jitsi site).
 */

return [

    // Must be an https address with a real certificate (e.g. meet.akilil.app):
    // phones and browsers refuse camera and microphone on anything else.
    // Left empty, video rooms answer "not set up yet" instead of a dead screen.
    'domain' => env('JITSI_DOMAIN'),
    'base_url' => env('JITSI_BASE_URL'),

    'use_jwt' => (bool) env('JITSI_USE_JWT', false),

    'jwt' => [
        'app_id' => env('JITSI_JWT_APP_ID'),
        'secret' => env('JITSI_JWT_SECRET'),
        'audience' => env('JITSI_JWT_AUDIENCE', 'jitsi'),
        'subject' => env('JITSI_JWT_SUBJECT', '*'),
        'algorithm' => 'HS256',
        // For rooms without a fixed end (groups, live). Booked sessions use
        // the moment their room locks.
        'lifetime_seconds' => (int) env('JITSI_JWT_LIFETIME_SECONDS', 60 * 60 * 6),
    ],

    'room_prefix' => env('JITSI_ROOM_PREFIX', 'akilil-'),

    'webhook_secret' => env('JITSI_WEBHOOK_SECRET'),

    'allowed_iframe_origins' => array_filter(
        array_map('trim', explode(',', (string) env('JITSI_ALLOWED_IFRAME_ORIGINS', '')))
    ),

    /*
     * Passed as URL hash `#config.key=value&…` (prefix added in JitsiService).
     * Keep lobby/prejoin off so camera + mic start immediately.
     */
    'iframe_config' => [
        'prejoinPageEnabled' => false,
        // prejoinConfig belongs in the server's custom-config.js only: Jitsi
        // starts without camera and microphone when the link carries it.
        // Never add enableLobby=false: Jitsi crashes on joining with it. The
        // lobby is off on our server (ENABLE_LOBBY=0).
        'requireDisplayName' => false,
        'startWithAudioMuted' => false,
        'startWithVideoMuted' => false,
        'startAudioOnly' => false,
        'disableDeepLinking' => true,
        'enableWelcomePage' => false,
        'enableClosePage' => false,
        'disableInviteFunctions' => true,
        'hideConferenceSubject' => true,
        'enableInsecureRoomNameWarning' => false,
        'disableSelfView' => false,
        'filmstrip.disableSelfView' => false,
        'disableFilmstripAutohiding' => true,
        'subject' => 'Akilil Meet',
        'localSubject' => 'Akilil Meet',
        'toolbarButtons' => [
            'microphone',
            'camera',
            'desktop',
            'chat',
            'raisehand',
            'tileview',
            'hangup',
            'settings',
            'fullscreen',
        ],
        'p2p.enabled' => false,
        'interfaceConfig.APP_NAME' => 'Akilil Meet',
        'interfaceConfig.NATIVE_APP_NAME' => 'Akilil',
        'interfaceConfig.PROVIDER_NAME' => 'Akilil',
        'interfaceConfig.SHOW_JITSI_WATERMARK' => false,
        'interfaceConfig.SHOW_WATERMARK_FOR_GUESTS' => false,
        'interfaceConfig.SHOW_BRAND_WATERMARK' => false,
        'interfaceConfig.SHOW_POWERED_BY' => false,
        'interfaceConfig.MOBILE_APP_PROMO' => false,
        'interfaceConfig.HIDE_DEEP_LINKING_LOGO' => true,
        'interfaceConfig.DEFAULT_BACKGROUND' => '#111314',
        'interfaceConfig.DEFAULT_LOGO_URL' => 'images/akilil-logo.svg',
        'interfaceConfig.DEFAULT_WELCOME_PAGE_LOGO_URL' => 'images/akilil-logo.svg',
    ],

    /*
     * Room modes. Each mode is a set of overrides layered on top of
     * `iframe_config`, so one Jitsi deployment serves very different rooms:
     *
     *   consult        1:1 / couples / family — everyone on camera.
     *   group          group therapy or a cooking class — tile view,
     *                  members join muted and raise a hand.
     *   broadcast_host the person going live — full controls.
     *   broadcast_view the audience — receive-only, no mic/camera buttons.
     *                  Chat, likes and gifts are drawn by the app on top.
     *
     * Viewer lock-down here is client configuration. For hard,
     * server-side receive-only at scale turn on Jitsi visitors
     * (see jitsi/AKILIL.md).
     */
    'modes' => [
        // One-to-one: connect the two people directly (peer to peer) when
        // their networks allow it. Lower delay, and it does not depend on
        // the video bridge's relay port being open.
        'consult' => [
            'p2p.enabled' => true,
            'toolbarButtons' => ['microphone', 'camera', 'chat', 'hangup', 'settings', 'fullscreen'],
        ],

        'group' => [
            'startWithAudioMuted' => true,
            'startWithVideoMuted' => false,
            'startInTileView' => true,
            'toolbarButtons' => [
                'microphone', 'camera', 'chat', 'raisehand', 'tileview',
                'participants-pane', 'hangup', 'settings', 'fullscreen',
            ],
        ],

        'broadcast_host' => [
            // The host fills the screen. The apps hide the grid, so grid view
            // would leave viewers with an empty page.
            'disableTileView' => true,
            'startWithAudioMuted' => false,
            'startWithVideoMuted' => false,
            'disableFilmstripAutohiding' => false,
            'filmstrip.disabled' => true,
            'toolbarButtons' => [
                'microphone', 'camera', 'desktop', 'participants-pane',
                'select-background', 'settings', 'hangup',
            ],
            'notifications' => [],
            'disableJoinLeaveSounds' => true,
        ],

        'broadcast_view' => [
            // The host fills the screen. The apps hide the grid, so grid view
            // would leave viewers with an empty page.
            'disableTileView' => true,
            'startWithAudioMuted' => true,
            'startWithVideoMuted' => true,
            'disableInitialGUM' => true,
            'startSilent' => false,
            'filmstrip.disabled' => true,
            'disableFilmstripAutohiding' => false,
            'disableSelfView' => true,
            'filmstrip.disableSelfView' => true,
            'hideParticipantsStats' => true,
            'disableRemoteMute' => true,
            'remoteVideoMenu.disabled' => true,
            'disableProfile' => true,
            'toolbarButtons' => [],
            'notifications' => [],
            'disableJoinLeaveSounds' => true,
            'interfaceConfig.TOOLBAR_ALWAYS_VISIBLE' => false,
        ],
    ],
];
