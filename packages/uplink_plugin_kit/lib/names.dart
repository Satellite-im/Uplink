/// Names a pack's own may not be or look like, and the icons it may draw: lists kept here as data, so this package
/// needs nothing of the app, and held to the app's own by its tests (test/plugin_kit_lists_test.dart in Uplink).
library;

/// packFold of every plugin Uplink ships with, its name and each of its sections' labels: a pack's name may fold to
/// none of these (name_reserved).
const Set<String> reservedPluginNames = {
  'appointments', 'autoleveler', 'claude', 'cleaner', 'codes', 'debtcollectors', 'deliveriestracking', 'discord',
  'fooddelivery', 'gameactivity', 'googlechat', 'humancheck', 'instagram', 'kindsoftext', 'likelyscams', 'linkpreviews',
  'livecaptions', 'matrix', 'messenger', 'microsoftteams', 'musicactivity', 'notificationsreceipts', 'notion', 'paymentreminders',
  'performance', 'political', 'quickactions', 'quiethours', 'recordcall', 'replies', 'salessolicitors', 'scribe', 'signal',
  'slack', 'soundboard', 'spam', 'spamfilter', 'spotify', 'telegram', 'translate', 'unknownnumbers',
  'voicechanger', 'wallet', 'watchtogether', 'whatsapp', 'x',
};

/// The icons a pack may name (its symbol, a section's, a button's): the names of the Lucide icons Uplink carries.
const Set<String> packIconNames = {
  'activity', 'alarm-clock', 'alert-circle', 'alert-triangle', 'align-left', 'anchor',
  'archive', 'archive-restore', 'arrow-down', 'arrow-down-to-line', 'arrow-left', 'arrow-right',
  'arrow-up', 'arrow-up-right-from-square', 'arrow-up-to-line', 'asterisk', 'at-sign', 'audio-lines',
  'ban', 'baseline', 'bell', 'bold', 'book', 'book-open',
  'book-open-text', 'bookmark', 'bookmark-check', 'bot', 'box-select', 'braces',
  'brain', 'brush-cleaning', 'calculator', 'calendar-days', 'calendar-plus', 'calendar-search',
  'calendar-x', 'chart-gantt', 'chart-no-axes-combined', 'check', 'check-check', 'check-circle-2',
  'check-square', 'chevron-down', 'chevron-left', 'chevron-right', 'chevron-up', 'chevrons-down',
  'chevrons-down-up', 'chevrons-up', 'chevrons-up-down', 'circle', 'circle-alert', 'circle-check',
  'circle-dashed', 'circle-dot', 'circle-help', 'circle-minus', 'circle-question-mark', 'circle-stop',
  'circle-user', 'circle-x', 'clipboard-paste', 'clock', 'code', 'code-square',
  'compass', 'contact-2', 'contact-round', 'copy', 'copy-plus', 'crown',
  'curly-braces', 'database', 'door-open', 'download', 'ear', 'edit',
  'edit-3', 'ellipsis', 'ellipsis-vertical', 'equal', 'eraser', 'external-link',
  'eye', 'eye-off', 'feather', 'file', 'file-code', 'file-plus',
  'file-text', 'film', 'flag', 'flame', 'flask-conical', 'folder',
  'folder-input', 'folder-open', 'folder-plus', 'gauge', 'ghost', 'git-branch',
  'globe', 'graduation-cap', 'grid-2-x-2-plus', 'grid-2x2-plus', 'grip-vertical', 'group',
  'hard-drive', 'hard-drive-download', 'hard-drive-upload', 'hash', 'heading', 'heading-1',
  'heading-2', 'heading-3', 'help-circle', 'highlighter', 'history', 'hourglass',
  'image', 'image-plus', 'info', 'italic', 'kanban-square', 'key-round',
  'laptop', 'layout-grid', 'layout-list', 'lightbulb', 'link', 'link-2',
  'list', 'list-checks', 'list-filter', 'list-ordered', 'list-plus', 'list-todo',
  'list-tree', 'loader-2', 'loader-circle', 'locate-fixed', 'lock', 'log-out',
  'magnet', 'mail', 'map-pin', 'map-pinned', 'maximize', 'megaphone',
  'menu', 'message-circle-question', 'message-circle-question-mark', 'message-square', 'message-square-dashed', 'message-square-plus',
  'message-square-quote', 'mic', 'minus', 'minus-circle', 'more-horizontal', 'more-vertical',
  'network', 'palette', 'panel-left', 'pause', 'pen-box', 'pen-line',
  'pen-square', 'pencil', 'pencil-line', 'phone', 'pin', 'pin-off',
  'play', 'plus', 'puzzle', 'refresh-cw', 'repeat', 'replace',
  'rotate-ccw', 'rotate-ccw-clock', 'rotate-cw', 'scan-text', 'scissors', 'scroll-text',
  'search', 'send', 'settings', 'shapes', 'share-2', 'shield-check',
  'sidebar', 'sigma', 'sliders-horizontal', 'smartphone', 'snowflake', 'sparkles',
  'spell-check', 'spline', 'square', 'square-arrow-out-up-right', 'square-check-big', 'square-code',
  'square-dashed', 'square-dashed-text', 'square-kanban', 'square-pen', 'square-radical', 'stars',
  'sticker', 'stop-circle', 'store', 'strikethrough', 'subscript', 'sun',
  'sun-moon', 'sunrise', 'superscript', 'swatch-book', 'table', 'tag',
  'terminal', 'text', 'text-align-start', 'text-cursor-input', 'text-quote', 'text-search',
  'text-select', 'text-selection', 'ticket', 'trash', 'trash-2', 'triangle-alert',
  'type', 'underline', 'undo-2', 'unlink', 'usb', 'user-2',
  'user-check', 'user-circle', 'user-group', 'user-minus', 'user-plus', 'user-round',
  'user-x', 'users', 'video', 'volume-2', 'wand-2', 'wand-sparkles',
  'waves', 'waves-horizontal', 'wifi', 'wifi-off', 'workflow', 'x',
  'x-circle', 'zoom-in', 'zoom-out',
};
