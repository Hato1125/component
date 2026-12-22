const std = @import("std");
const ui = @import("kumiki");
const Color = ui.gfx.Color;

pub const Palette = struct {
    base: Color,
    surface: Color,
    sunken: Color,
    divider: Color,
    border: Color,
    text: Color,
    subtle: Color,
    disabled: Color,
    accent: Color,
    ink: Color,
    danger: Color,
    warning: Color,
    success: Color,
};

pub const light: Palette = .{
    .base = .rgb(0xffffff),
    .surface = .rgb(0xf5f5f5),
    .sunken = .rgb(0xeeeeee),
    .divider = .rgb(0xdedede),
    .border = .rgb(0xbebebe),
    .text = .rgb(0x161616),
    .subtle = .rgb(0x5d5d5d),
    .disabled = .rgb(0x9e9e9e),
    .accent = .rgb(0x161616),
    .ink = .rgb(0xffffff),
    .danger = .rgb(0xad4541),
    .warning = .rgb(0x916102),
    .success = .rgb(0x15813d),
};

pub const dark: Palette = .{
    .base = .rgb(0x000000),
    .surface = .rgb(0x0f0f0f),
    .sunken = .rgb(0x1d1d1d),
    .divider = .rgb(0x292929),
    .border = .rgb(0x3a3a3a),
    .text = .rgb(0xe4e4e4),
    .subtle = .rgb(0x989898),
    .disabled = .rgb(0x555555),
    .accent = .rgb(0xe4e4e4),
    .ink = .rgb(0x0d0d0d),
    .danger = .rgb(0xc55a55),
    .warning = .rgb(0xab7302),
    .success = .rgb(0x349651),
};

pub const Mode = enum {
    dark,
    light,
};

pub const Theme = struct {
    mode: Mode = .light,

    pub fn palette(self: Theme) Palette {
        return switch (self.mode) {
            .dark => dark,
            .light => light,
        };
    }
};

// Black or white, as opaque as it takes to look like `color` over `base`.
// Both have to be grays.
pub fn veil(base: Color, color: Color) Color {
    const from: f32 = @floatFromInt(base.r);
    const to: f32 = @floatFromInt(color.r);
    const ink: Color = if (to < from) .black else .white;
    const range = @abs(@as(f32, @floatFromInt(ink.r)) - from);

    return ink.alpha(if (range == 0) 0 else @abs(to - from) / range);
}

pub const space = struct {
    pub const xs: f32 = 4;
    pub const s: f32 = 8;
    pub const m: f32 = 12;
    pub const l: f32 = 16;
    pub const xl: f32 = 24;
    pub const xxl: f32 = 32;
    pub const page: f32 = 48;
};

pub const radius = struct {
    pub const s: f32 = 4;
    pub const m: f32 = 8;
    pub const l: f32 = 12;
    pub const xl: f32 = 20;
    pub const xxl: f32 = 28;
};

pub const ring = struct {
    pub const width: f32 = 2;
    pub const offset: f32 = 2;
};

pub const line: f32 = 1;
pub const height: f32 = 36;
pub const icon: f32 = 16;

pub const press = struct {
    pub const by: f32 = 0.9;
    pub const inset: f32 = 1.5;
};

pub const motion = ui.tween(.{
    .duration = 0.125,
    .curve = .ease_out,
});

// Only for positions and sizes: a color that overshoots looks as if it
// blinked.
pub const spring = ui.spring(.{
    .damping = 0.45,
    .stiffness = 900,
});

// In ems.
pub const tracking: f32 = -0.02;

pub const Weight = enum {
    bold,
    regular,
};

pub const Role = enum {
    body,
    caption,
    display,
    h1,
    h2,
    h3,
    tiny,
    title,

    pub fn size(self: Role) f32 {
        return switch (self) {
            .display => 39,
            .title => 32,
            .h1 => 22,
            .h2 => 19,
            .h3 => 16,
            .body => 13,
            .caption => 11,
            .tiny => 9,
        };
    }

    pub fn lineHeight(self: Role) f32 {
        return switch (self) {
            .display => 48,
            .title => 40,
            .h1 => 28,
            .h2 => 24,
            .h3, .body => 20,
            .caption => 16,
            .tiny => 12,
        };
    }

    pub fn weight(self: Role) Weight {
        return switch (self) {
            .display, .title, .h1, .h2, .h3 => .bold,
            .body, .caption, .tiny => .regular,
        };
    }
};

pub const Tone = enum {
    accent,
    danger,
    disabled,
    ink,
    subtle,
    success,
    text,
    warning,

    pub fn color(self: Tone, palette: Palette) Color {
        return switch (self) {
            inline else => |tone| @field(palette, @tagName(tone)),
        };
    }
};

pub const fonts = struct {
    pub const regular = "DMSans-Medium";
    pub const bold = "DMSans-Bold";
    pub const regular_fallback = "NotoSansJP-Medium";
    pub const bold_fallback = "NotoSansJP-Bold";
    pub const icons = "Solar";
    pub const icons_fill = "Solar-Fill";

    pub fn of(weight: Weight) []const u8 {
        return switch (weight) {
            .bold => bold,
            .regular => regular,
        };
    }

    pub fn fallback(weight: Weight) []const u8 {
        return switch (weight) {
            .bold => bold_fallback,
            .regular => regular_fallback,
        };
    }

    // For the `fonts` of a scene. `assets` is the directory that the
    // package gives by that name.
    pub fn paths(comptime assets: []const u8) []const [:0]const u8 {
        return &.{
            assets ++ "/" ++ regular ++ ".ttf",
            assets ++ "/" ++ bold ++ ".ttf",
            assets ++ "/" ++ regular_fallback ++ ".otf",
            assets ++ "/" ++ bold_fallback ++ ".otf",
            assets ++ "/" ++ icons ++ ".ttf",
            assets ++ "/" ++ icons_fill ++ ".ttf",
        };
    }
};

test "a veil over the base looks like the color" {
    try std.testing.expectEqual(Color.black.alpha(17.0 / 255.0), veil(light.base, light.sunken));
    try std.testing.expectEqual(Color.white.alpha(29.0 / 255.0), veil(dark.base, dark.sunken));
}
