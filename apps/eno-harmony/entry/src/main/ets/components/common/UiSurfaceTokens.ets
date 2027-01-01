export const UI_RADIUS_NONE = 0;
export const UI_RADIUS_XS = 4;
export const UI_RADIUS_LARGE = 16;
export const UI_RADIUS_DIALOG = 24;
export const UI_RADIUS_SHEET_TOP = 32;
export const UI_RADIUS_SMALL_CONTROL = 8;
export const UI_RADIUS_CONTENT = 12;
export const UI_RADIUS_CARD = 20;
export const UI_RADIUS_CAPSULE = 999;
export const UI_RADIUS_CONTROL = UI_RADIUS_SMALL_CONTROL;
export const UI_RADIUS_CONTAINER = UI_RADIUS_CONTENT;
export const UI_RADIUS_PILL = UI_RADIUS_CAPSULE;

export enum GlassLevel {
  UltraThin = 1,
  Thin,
  Regular,
  Thick,
  UltraThick,
}

const GLASS_BLUR_RADII: number[] = [4, 8, 12, 16, 20];

export function glassBlurRadius(level: GlassLevel): number {
  return GLASS_BLUR_RADII[level - 1];
}

export const SHEET_GLASS_LEVEL = GlassLevel.Thin;
export const FLOATING_GLASS_LEVEL = GlassLevel.Regular;
export const PREVIEW_CAPSULE_GLASS_LEVEL = GlassLevel.Thick;
export const PANE_GLASS_LEVEL = GlassLevel.Thick;
export const PANE_GLASS_BRIGHTNESS_LIGHT = 1.31;
export const PANE_GLASS_BRIGHTNESS_DARK = 1.13;
export const DRAWER_GLASS_LEVEL = GlassLevel.UltraThick;

export const UI_MOTION_FEEDBACK_MS = 80;
export const UI_MOTION_REVEAL_MS = 150;
export const UI_MOTION_LAYOUT_MS = 200;
export const UI_MOTION_BUSY_CYCLE_MS = 1000;
export const UI_MOTION_SPLASH_FADE_MS = 220;
export const UI_MOTION_HANDOFF_SPINNER_MS = 200;
export const UI_MOTION_HANDOFF_DELAY_MS = 300;
export const UI_MOTION_HANDOFF_MOVE_MS = 650;
export const UI_MOTION_HANDOFF_PANEL_MS = 420;
export const UI_MOTION_HANDOFF_SLOGAN_DELAY_MS = 100;
export const UI_MOTION_HANDOFF_SLOGAN_MS = 500;
export const UI_MOTION_HANDOFF_SETTLE_MS = 60;
export const UI_MOTION_ONBOARDING_DEMO_MS = 1900;
export const UI_MOTION_INSTANT = UI_MOTION_FEEDBACK_MS;
export const UI_MOTION_FAST = UI_MOTION_REVEAL_MS;
export const UI_MOTION_BASE = UI_MOTION_LAYOUT_MS;
export const UI_MOTION_SPINNER_CYCLE = UI_MOTION_BUSY_CYCLE_MS;

export const UI_CURVE_ENTER: Curve = Curve.EaseOut;
export const UI_CURVE_EXIT: Curve = Curve.EaseIn;
export const UI_CURVE_MOVE: Curve = Curve.EaseInOut;
export const HANDOFF_BRAND_CURVE: number[] = [0.33, 0, 0.18, 1];
export const HANDOFF_PANEL_CURVE: number[] = [0.35, 0.1, 0.25, 1];
export const HANDOFF_SLOGAN_CURVE: number[] = [0.55, 0.06, 0.38, 0.96];
export const HANDOFF_PANEL_OFFSET = 20;
export const ONBOARDING_SPRING_MASS = 0.78;
export const ONBOARDING_SPRING_STIFFNESS = 210;
export const ONBOARDING_SPRING_DAMPING = 24;
export const ONBOARDING_GLOW_OPACITY = 0.62;


export const WALLPAPER_GRID_BREAKPOINT = '480vp';
export const CHAT_SINGLE_PANE_MAX_WIDTH = 1280;
export const CHAT_SPLIT_STREAM_MAX_WIDTH = 940;
export const CONVERSATION_LIST_TOP_INSET = 8;
export const CONVERSATION_JUMP_RIGHT_INSET = 19;
export const UI_CONVERSATION_SEGMENT_MAX_WIDTH = 360;
export const CONVERSATION_NAVIGATION_BLUR_END = 20;
export const CONVERSATION_NAVIGATION_PANEL_BLUR_END = 40;
export const CONVERSATION_HEADER_MASK_HEIGHT = 94;
export const CONVERSATION_HEADER_TITLE_MASK_HEIGHT = 56;
export const CONVERSATION_HEADER_MASK_OPACITY = 0.96;
export const CONVERSATION_HEADER_MASK: Array<[ResourceColor, number]> = [
  ['#00FFFFFF', 0], ['#FFFFFFFF', 0.20], ['#FFFFFFFF', 0.69], ['#BFFFFFFF', 0.81],
  ['#40FFFFFF', 0.94], ['#00FFFFFF', 1],
];
export const CONVERSATION_CONTEXT_HEADER_SPACER = 36;
export const CONVERSATION_CONTEXT_HEADER_FONT = 17;
export const CONVERSATION_CONTEXT_HEADER_LINE_HEIGHT = 24;
export const CONVERSATION_CONTEXT_HEADER_DIVIDER = 0.5;
export const SELECTION_OUTLINE_WIDTH = 2;
export const SHEET_PRIMARY_ACTION_HEIGHT = 50;
export const SHEET_DISABLED_OPACITY = 0.45;
export const GLASS_RIM_WIDTH = '1px';
export const STATUS_CAPSULE_BORDER_WIDTH = 0.5;
export const LOCAL_STATUS_BORDER_WIDTH = 1;
export const GLASS_SHADOW_RADIUS = 24;
export const GLASS_SHADOW_OFFSET_Y = 6;
export const GLASS_CARD_SHEEN_STOP = 0.45;
export const GLASS_LOCAL_SHADOW_RADIUS = 4;
export const GLASS_LOCAL_SHADOW_OFFSET_Y = 1;
export const SURFACE_HOVER_OPACITY = 0.08;
export const HOME_OPEN_CONTENT_OPACITY = 0.55;
export const SURFACE_PRESSED_OPACITY = 0.10;
export const SURFACE_SELECTED_OPACITY = 0.12;
export const SURFACE_DISABLED_CONTENT_OPACITY = 0.38;
export const SURFACE_DISABLED_CONTAINER_OPACITY = 0.12;
export const SURFACE_REDUCED_MOTION_MS = UI_MOTION_FEEDBACK_MS;

export const ACTIVITY_HALO_RADIUS = 30;
export const ACTIVITY_HALO_PEAK_OPACITY = 0.66;
export const ACTIVITY_HALO_LOW_OPACITY = 0.24;
export const ACTIVITY_HALO_LOW_SCALE = 0.87;
export const ACTIVITY_HALO_HALF_PERIOD_MS = 1050;
export const ACTIVITY_HALO_INNER_STOP = 0.77;
export const ACTIVITY_HALO_PEAK_STOP = 0.84;

export const SURFACE_GRID_GAP = 12;
export const SURFACE_LIST_DIVIDER_START = 48;
export const SURFACE_LIST_DIVIDER_END = 12;
export const SURFACE_LIST_DIVIDER_WIDTH = 1;


export const DRAWER_WIDTH = 320;
export const DRAWER_MAX_WIDTH = 560;
export const DRAWER_SCRIM_MIN = 44;
export const DRAWER_RAIL_INSIDE = 8;
export const DRAWER_RAIL_OUTSIDE = 16;
export const DRAWER_NARROW_WINDOW = 380;
export const DRAWER_NARROW_RATIO = 0.85;
export const DRAWER_EDGE = 24;
export const DRAWER_FLING = 600;
export const DRAWER_AVATAR = 32;
export const DRAWER_GROUP_MIN_HEIGHT = 52;
export const DRAWER_COMPANION_AVATAR = 44;
export const DRAWER_COMPANION_MIN_HEIGHT = 56;
export const DRAWER_COMPANION_GAP = 10;
export const DRAWER_COMPANION_PADDING_X = 14;
export const DRAWER_COMPANION_PADDING_Y = 9;
export const DRAWER_COMPANION_ROW_GAP = 2;
export const HELLO_LOGO = 64;
export const HELLO_LOGO_COMPACT = 44;
export const CHAT_REACTION_SIZE = 32;
export const CHAT_REACTION_INSET = 10;
export const CHAT_REACTION_BORDER_OPACITY = 0.5;

export const GROUP_AVATAR_SIZE = 28;
export const GROUP_HEADER_AVATAR_SIZE = 32;
export const GROUP_SETTINGS_AVATAR = 64;
export const GROUP_AVATAR_RING = 1;
export const GROUP_SETTINGS_ROW_AVATAR = 40;
export const GROUP_SETTINGS_CAMERA_BADGE = 24;
export const GROUP_SETTINGS_ROW_DIVIDER = 68;
export const GROUP_CREATE_MAX_WIDTH = 640;
export const GROUP_AUTHOR_GAP = 10;
export const GROUP_QUOTE_STRIPE = 3;
export const GROUP_PROCESS_RAIL_INSET = 6;
export const GROUP_QUOTE_MAX_WIDTH = 560;
export const GROUP_QUOTE_TRIGGER = 52;
export const GROUP_UNREAD_LINE_OPACITY = 0.30;
export const GROUP_MENTION_PICKER_HEIGHT = 240;
export const GROUP_IMAGE_TILE_NARROW = 96;
export const GROUP_IMAGE_TILE_WIDE = 168;
export const GROUP_IMAGE_TILE_SINGLE = 240;
export const GROUP_HEADER_NOTIFICATION_DOT = 7;
export const GROUP_SWIPE_START = 10;
export const GROUP_SWIPE_LIMIT = 80;
export const GROUP_SWIPE_BADGE = 36;
export const GROUP_THREAD_AVATAR = 20;
export const GROUP_THREAD_AVATAR_BORDER = 2;
export const GROUP_THREAD_AVATAR_OVERLAP = 6;
export const GROUP_THREAD_ENTRY_HEIGHT = 32;
