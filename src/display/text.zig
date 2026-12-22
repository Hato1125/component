const ui = @import("kumiki");
const Color = ui.gfx.Color;

const Ink = @import("../shared/ink.zig").Ink;
const tokens = @import("../design/tokens.zig");
const fonts = tokens.fonts;
const Role = tokens.Role;
const Theme = tokens.Theme;
const Tone = tokens.Tone;

pub fn inkOf(read: ui.Reads(.{Ink})) Color {
    return read.get(Ink).color;
}

// `content` is the text or a function that returns it.
fn In(comptime role: Role) type {
    return struct {
        fn make(content: anytype) @TypeOf(ui.text(content).color(ui.animate(inkOf, tokens.motion))) {
            return ui.text(content)
                .size(role.size())
                .lineHeight(role.lineHeight())
                .letterSpacing(tokens.tracking * role.size())
                .font(fonts.of(role.weight()))
                .fallback(fonts.fallback(role.weight()))
                .color(ui.animate(inkOf, tokens.motion));
        }
    };
}

pub const display = In(.display).make;
pub const title = In(.title).make;
pub const h1 = In(.h1).make;
pub const h2 = In(.h2).make;
pub const h3 = In(.h3).make;
pub const text = In(.body).make;
pub const caption = In(.caption).make;
pub const tiny = In(.tiny).make;

// text("Saved")
//     .apply(bold)
pub fn bold(view: anytype) @TypeOf(view) {
    var next = view.font(fonts.bold);
    next.values.fallback = @splat(null);

    return next.fallback(fonts.bold_fallback);
}

fn Toned(comptime chosen: Tone) type {
    return struct {
        fn color(read: ui.Reads(.{Theme})) Color {
            return chosen.color(read.get(Theme).palette());
        }
    };
}

// text("Saved")
//     .color(tone(.subtle))
pub fn tone(comptime chosen: Tone) @TypeOf(ui.animate(Toned(chosen).color, tokens.motion)) {
    return ui.animate(Toned(chosen).color, tokens.motion);
}
