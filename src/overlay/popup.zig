const ui = @import("kumiki");
const Border = ui.gfx.Border;
const Color = ui.gfx.Color;

const hug = @import("hug.zig").hug;
const tokens = @import("../design/tokens.zig");
const space = tokens.space;
const Theme = tokens.Theme;

pub const gap = space.xs;
pub const closed = false;

const duration: f32 = 0.15;
const tint_opacity: f32 = 0.8;
const shown_scale: f32 = 1;
const hidden_scale: f32 = 0.95;
const fade = ui.tween(.{
    .duration = duration,
    .curve = .ease_out,
});

// The point of the anchor that the panel comes out of, and the point of the
// panel that goes there.
const Side = struct {
    from: ui.Alignment,
    to: ui.Alignment,
};

const below: Side = .{
    .from = .bottom_left,
    .to = .top_left,
};

fn hasWithin(View: type) bool {
    return @typeInfo(View) == .@"struct" and @hasDecl(View, "within");
}

pub fn Told(View: type, Target: type) type {
    return if (hasWithin(View)) @TypeOf(@as(View, .{}).within(Target)) else View;
}

// What is inside cannot look up a popup whose type it does not know, so the
// popup tells it the bool that keeps it open.
pub fn told(comptime view: anytype, Target: type) Told(@TypeOf(view), Target) {
    return if (comptime hasWithin(@TypeOf(view))) view.within(Target) else view;
}

// The gap lies between the panel and the anchor.
fn apart(comptime side: Side) ui.Insets {
    const across = side.from.y == side.to.y;

    return .{
        .left = if (across and side.from.x > side.to.x) gap else 0,
        .right = if (across and side.from.x < side.to.x) gap else 0,
        .top = if (side.from.y > side.to.y) gap else 0,
        .bottom = if (side.from.y < side.to.y) gap else 0,
    };
}

fn Popup(
    comptime anchor: anytype,
    comptime content: anytype,
    Target: type,
    comptime side: Side,
    comptime placementOf: anytype,
    comptime tinted: bool,
) type {
    return struct {
        const Self = @This();

        const catcher = ui.overlay(.at(0, 0), ui.shape(.rectangle)
            .fill(if (tinted) Color.rgb(0x000000).alpha(tint_opacity) else Color.transparent)
            .onPointer(dismiss));

        // A tint fades out with the panel. On its way out, it lets the
        // pointer through.
        const behind = if (tinted)
            ui.when(isOpen, catcher)
                .linger(duration)
                .opacity(ui.animate(opacityOf, fade))
        else
            ui.when(isOpen, catcher);

        const surface = ui.shape(.rectangle)
            .fill(ui.animate(fillOf, tokens.motion))
            .stroke(ui.animate(edgeOf, tokens.motion))
            .radius(tokens.radius.l);

        const hugged = hug(ui.column(.{told(content, Target)})
            .padding(space.xs)
            .bg(surface));

        // The panel stays a while after it closes, so that it can fade out.
        const shown = ui.when(isOpen, hugged.padding(if (@TypeOf(placementOf) == void) apart(side) else .{}))
            .linger(duration)
            .opacity(ui.animate(opacityOf, fade))
            .scale(ui.animate(scaleOf, fade));

        const panel = if (@TypeOf(placementOf) == void)
            ui.overlay(.{ .anchored = side.from }, shown)
                .attach(side.to)
        else
            ui.overlay(.at(0, 0), shown)
                .place(placementOf);

        pub const view = if (Target == void)
            @compileError("a popup needs .bind")
        else
            ui.stack(.{
                behind,
                anchor,
                panel,
            })
                .onShortcut(.{
                .global,
                .escape,
            }, close);

        pub fn bind(_: Self, comptime to: anytype) Popup(anchor, content, @TypeOf(to), side, placementOf, tinted) {
            return .{};
        }

        // Where the panel comes out: `to` of the panel goes to `from` of the
        // anchor. It is below the anchor unless this says otherwise.
        pub fn place(_: Self, comptime from: ui.Alignment, comptime to: ui.Alignment) Popup(anchor, content, Target, .{
            .from = from,
            .to = to,
        }, {}, tinted) {
            return .{};
        }

        // Puts the panel where `to` says instead, a function that returns a
        // `ui.Placement`, such as the point in the window where the pointer
        // was pressed.
        pub fn at(_: Self, comptime to: anytype) Popup(anchor, content, Target, side, to, tinted) {
            return .{};
        }

        // Darkens what lies behind the panel.
        pub fn tint(_: Self) Popup(anchor, content, Target, side, placementOf, true) {
            return .{};
        }

        fn isOpen(read: ui.Reads(.{Target.Owner})) bool {
            return Target.get(read.get(Target.Owner));
        }

        fn opacityOf(read: ui.Reads(.{Target.Owner})) f32 {
            return if (Target.get(read.get(Target.Owner))) 1 else 0;
        }

        fn scaleOf(read: ui.Reads(.{Target.Owner})) f32 {
            return if (Target.get(read.get(Target.Owner))) shown_scale else hidden_scale;
        }

        fn close(write: ui.Writes(.{Target.Owner})) bool {
            const owner = write.get(Target.Owner);
            if (!Target.get(owner)) return false;

            Target.set(owner, closed);

            return true;
        }

        // A press outside of the panel only closes it.
        fn dismiss(pointer: ui.input.Pointer, write: ui.Writes(.{Target.Owner})) bool {
            if (pointer.phase == .down) Target.set(write.get(Target.Owner), closed);

            return true;
        }

        fn fillOf(read: ui.Reads(.{Theme})) Color {
            return read.get(Theme).palette().base;
        }

        fn edgeOf(read: ui.Reads(.{Theme})) Border {
            return .{
                .width = tokens.line,
                .color = read.get(Theme).palette().divider,
            };
        }
    };
}

// `anchor` with `content` on a panel in front of everything, open while the
// bool that `.bind` names is true. A press outside of the panel or Escape
// closes it. `.tint` darkens what lies behind the panel.
//
// popup(button(.{text("Options")}).on(flip(App, "options")), content)
//     .bind(at(App, "options"))
//     .place(.top_left, .bottom_left)
pub fn popup(comptime anchor: anytype, comptime content: anytype) Popup(anchor, content, void, below, {}, false) {
    return .{};
}
