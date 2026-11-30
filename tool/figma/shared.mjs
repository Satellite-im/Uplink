// Names shared by tool/figma/pack.mjs and push.mjs.

/** The variable's name in Figma: App/ink, Glacier/gray/3, Activity/sync. */
export function varName(token) {
  const m = token.match(/^(app|glacier|activity)-(.*)$/);
  if (!m) return token;
  const group = { app: 'App', glacier: 'Glacier', activity: 'Activity' }[m[1]];
  const scale = m[2].match(/^([a-z]+)-(\d+)$/);
  return scale ? `${group}/${scale[1]}/${scale[2]}` : `${group}/${m[2]}`;
}

// ---- where each screen goes in the file ----

export function place(name) {
  const rules = [
    [/^flow-/, 'Onboarding flow'],
    [/^(0-|alpha-invite|username-prompt|sign-up-from|welcome|account)/, 'Onboarding'],
    [/^(1-|11-frame|x-delete|sidebar-connecting)/, 'Conversations'],
    [/^(2-|3-|4-|x-inbox|x-reaction|schedule-send|snooze|unread-mentions|emoji-|souls-|recording-words-bubbles|plugin-cards-bubbles|badge-showcase-bubbles|quick-row|word-check|report-message|chat-phone|thread-chat|composer|poof)/, 'Thread'],
    [/^(16-inbox|19-gm|19-rcs|helper-|inbox)/, 'Inbox & Networks'],
    [/^(19-voice|21-hangout|21-video|22-hangout|call-|share-|voice-changer|smoke-call|tile-|soundboard|dj-|lossless|queue-|phone|people-phone|cards|pieces-phone|quiet-phone|video|flip-)/, 'Calls & Voice'],
    [/^(circle|space|open-space|14-group|15-groups|20-|badge-showcase-channel|plugin-cards-circle|recording-words-circle|sms-members|new-poll|slow-mode|telegram-|slack-|line-|one-to-one|loading-)/, 'Groups & Circles'],
    [/^(files|my-files|18-cleaner)/, 'Files'],
    [/^(blocked|add-me|13-friends|15-contacts|17-add-friend|profile-|cosmetics|report|people-reports|admin-)/, 'People & Profiles'],
    [/^(mac-|desk)/, 'Desktop app'],
    [/^(5-|6-|7-|8-|9-|10-pair|12-|17-summary|l10n-|feedback|whats-new|wallet-)/, 'Settings'],
  ];
  for (const [re, page] of rules) if (re.test(name)) return page;
  return 'More screens';
}
