/* Akilil Meet room defaults */
config.prejoinPageEnabled = false;
config.prejoinConfig = { enabled: false };
// No enableLobby=false here: this Jitsi version crashes on joining with it.
// The lobby is off on the server instead (ENABLE_LOBBY=0).
config.requireDisplayName = false;
config.startWithAudioMuted = false;
config.startWithVideoMuted = false;
config.disableDeepLinking = true;
config.enableWelcomePage = false;
config.enableClosePage = false;
config.disableInviteFunctions = true;
config.hideConferenceSubject = true;
config.disableSelfView = false;
config.filmstrip = config.filmstrip || {};
config.filmstrip.disableSelfView = false;
config.disableFilmstripAutohiding = true;
config.p2p = { enabled: false };
config.defaultLocalDisplayName = 'You';
config.subject = 'Akilil Meet';
config.localSubject = 'Akilil Meet';
config.defaultLogoUrl = 'images/akilil-logo.svg';
config.disabledNotifications = [
  'notify.disconnected',
  'dialog.kickTitle',
];
config.toolbarButtons = [
  'microphone',
  'camera',
  'desktop',
  'chat',
  'raisehand',
  'tileview',
  'hangup',
  'settings',
  'fullscreen',
];
