const std = @import("std");
const ui = @import("kumiki");
const Border = ui.gfx.Border;
const Color = ui.gfx.Color;
const Corners = ui.gfx.Corners;
const Motion = ui.motion.Motion;

const caption = @import("../display/text.zig").caption;
const Disabled = @import("../shared/disabled.zig").Disabled;
const ink = @import("../shared/ink.zig");
const part = @import("../shared/part.zig");
const tokens = @import("../design/tokens.zig");
const space = tokens.space;
const Theme = tokens.Theme;
const tone = @import("../display/text.zig").tone;

pub const width: f32 = 240;
pub const breakpoint: f32 = 600;
pub const min_body: f32 = breakpoint - width;

pub const duration: f32 = 0.225;
pub const slide = ui.tween(.{
    .duration = duration,
    .curve = .ease_out,
});

const closed = false;

pub const Side = enum {
    left,
    right,
};

fn hasWithin(View: type) bool {
    return @typeInfo(View) == .@"struct" and @hasDecl(View, "within");
}

fn Shelved(comptime views: anytype, Shelf: type) type {
    var types: [views.len]type = undefined;
    for (0..views.len) |i| {
        const View = @TypeOf(views[i]);
        types[i] = if (hasWithin(View)) @TypeOf(views[i].within(Shelf)) else View;
    }

    return @Tuple(&types);
}

// The items cannot look up a sidebar whose type they do not know, so the
// sidebar tells them.
fn shelved(comptime views: anytype, Shelf: type) Shelved(views, Shelf) {
    var result: Shelved(views, Shelf) = undefined;
    for (0..views.len) |i|
        result[i] = if (hasWithin(@TypeOf(views[i]))) views[i].within(Shelf) else views[i];

    return result;
}

fn areGroups(comptime items: anytype) bool {
    for (0..items.len) |i|
        if (!@hasDecl(@TypeOf(items[i]), "is_group")) return false;

    return true;
}

fn Sidebar(
    comptime items: anytype,
    comptime body: anytype,
    Target: type,
    comptime from: Side,
    comptime body_width: f32,
) type {
    return struct {
        room: ?f32 = null,
        // When the room was first known.
        since: f64 = 0,

        const Self = @This();

        const shifted = ui.modifiers.frame(body, .{
            .min_width = ui.geometry.inf,
            .min_height = ui.geometry.inf,
        })
            .padding(ui.animate(shiftOf, paceOf));

        const scrim = ui.when(isModal, ui.shape(.rectangle)
            .fill(.transparent)
            .onPointer(dismiss)
            .cover(isModal));

        // Only the line toward the body is seen: the others are clipped off.
        const outside: ui.Insets = .{
            .left = if (from == .left) -tokens.line else 0,
            .right = if (from == .right) -tokens.line else 0,
            .top = -tokens.line,
            .bottom = -tokens.line,
        };

        const back = ui.stack(.{
            ui.shape(.rectangle)
                .fill(ui.animate(fillOf, tokens.motion))
                .stroke(ui.animate(edgeOf, tokens.motion))
                .radius(ui.animate(cornersOf, tokens.motion))
                .padding(outside),
            ui.shape(.rectangle)
                .fill(ui.animate(lineOf, tokens.motion))
                .frame(.{ .width = tokens.line }),
        })
            .alignment(if (from == .left) .right else .left);

        const list = ui.column(shelved(items, Self))
            .gap(if (areGroups(items)) space.l else space.xs)
            .cross(.stretch)
            .padding(space.s)
            .frame(.{
                .width = width,
                .min_height = ui.geometry.inf,
                .alignment = .top,
            })
            .bg(back)
            .cover(isOpen);

        const panel = ui.when(isOpen, list)
            .linger(duration)
            .offset(ui.animate(placeOf, paceOf));

        pub const view = if (Target == void)
            @compileError("a sidebar needs .bind")
        else
            ui.stack(.{
                shifted,
                scrim,
                panel,
            })
                .alignment(if (from == .left) .top_left else .top_right)
                .clip(0)
                .onSize(fit)
                .onShortcut(.{
                .global,
                .escape,
            }, escape);

        pub fn bind(_: Self, comptime to: anytype) Sidebar(items, body, @TypeOf(to), from, body_width) {
            return .{};
        }

        pub fn edge(_: Self, comptime to: Side) Sidebar(items, body, Target, to, body_width) {
            return .{};
        }

        // The sidebar floats where it would leave the body narrower than
        // this.
        pub fn minBody(_: Self, comptime to: f32) Sidebar(items, body, Target, from, to) {
            return .{};
        }

        const Read: type = ui.Reads(.{
            Self,
            Target.Owner,
        });

        fn fit(self: *Self, size: ui.Extent, cx: ui.Context) void {
            if (self.room == null) self.since = cx.now();
            self.room = size.width;
        }

        fn isFloating(self: *const Self) bool {
            const room = self.room orelse return false;

            return room - width < body_width;
        }

        fn isOpen(read: ui.Reads(.{Target.Owner})) bool {
            return Target.get(read.get(Target.Owner));
        }

        fn isModal(read: Read) bool {
            return read.get(Self).isFloating() and Target.get(read.get(Target.Owner));
        }

        // What the first layout finds out is not a change to animate.
        fn paceOf(self: *const Self, cx: ui.Context) Motion {
            return if (cx.now() == self.since) .instant else slide;
        }

        fn shiftOf(read: Read) ui.Insets {
            const docked = !read.get(Self).isFloating() and Target.get(read.get(Target.Owner));
            const room: f32 = if (docked) width else 0;

            return switch (from) {
                .left => .{ .left = room },
                .right => .{ .right = room },
            };
        }

        fn placeOf(read: ui.Reads(.{Target.Owner})) ui.Point {
            if (Target.get(read.get(Target.Owner))) return .{};

            return .{ .x = if (from == .left) -width else width };
        }

        fn fillOf(read: ui.Reads(.{Theme})) Color {
            return read.get(Theme).palette().base;
        }

        fn edgeOf(self: *const Self, read: ui.Reads(.{Theme})) Border {
            const line = read.get(Theme).palette().divider;

            return .{
                .width = tokens.line,
                .color = if (self.isFloating()) line else line.alpha(0),
            };
        }

        fn lineOf(self: *const Self, read: ui.Reads(.{Theme})) Color {
            const line = read.get(Theme).palette().divider;

            return if (self.isFloating()) line.alpha(0) else line;
        }

        fn cornersOf(self: *const Self) Corners {
            const round: f32 = if (self.isFloating()) tokens.radius.m else 0;

            return switch (from) {
                .left => .{
                    .top_right = round,
                    .bottom_right = round,
                },
                .right => .{
                    .top_left = round,
                    .bottom_left = round,
                },
            };
        }

        fn dismiss(owner: *Target.Owner, pointer: ui.input.Pointer) bool {
            if (pointer.phase == .down) Target.set(owner, closed);

            return true;
        }

        fn escape(self: *const Self, write: ui.Writes(.{Target.Owner})) bool {
            const owner = write.get(Target.Owner);
            if (!self.isFloating() or !Target.get(owner)) return false;

            Target.set(owner, closed);

            return true;
        }

        pub fn leave(self: *const Self, write: ui.Writes(.{Target.Owner})) bool {
            if (self.isFloating()) Target.set(write.get(Target.Owner), closed);

            return false;
        }
    };
}

// `body` with `items`, made by `item` or `group`, at an edge. Open while the
// bool that `.bind` names is true.
//
// sidebar(.{home, settings}, content)
//     .bind(at(App, "sidebar"))
pub fn sidebar(
    comptime items: anytype,
    comptime body: anytype,
) Sidebar(items, body, void, .left, min_body) {
    return .{};
}

fn stay() bool {
    return false;
}

fn Item(
    comptime body: anytype,
    Target: type,
    comptime chosen: anytype,
    comptime action: anytype,
    comptime disabled: anytype,
    Shelf: type,
) type {
    return struct {
        const Self = @This();

        const content = ui.row(body)
            .gap(space.s)
            .cross(.center)
            .padding(ui.Insets.xy(space.m, space.s));

        pub const view = if (@TypeOf(chosen) == void)
            @compileError("an item needs .bind and .value")
        else
            part.part(disabled, ink.dimmed, part.face(content, fillOf, tokens.radius.m)
                .onTap(part.guard)
                .onTap(pick)
                .onTap(if (Shelf == void) stay else Shelf.leave)
                .onTap(action));

        pub fn bind(_: Self, comptime to: anytype) Item(body, @TypeOf(to), chosen, action, disabled, Shelf) {
            return .{};
        }

        pub fn value(_: Self, comptime to: Target.Value) Item(body, Target, to, action, disabled, Shelf) {
            return .{};
        }

        pub fn on(_: Self, comptime to: anytype) Item(body, Target, chosen, to, disabled, Shelf) {
            return .{};
        }

        pub fn disable(_: Self, comptime to: anytype) Item(body, Target, chosen, action, to, Shelf) {
            return .{};
        }

        pub fn within(_: Self, To: type) Item(body, Target, chosen, action, disabled, To) {
            return .{};
        }

        fn pick(owner: *Target.Owner) bool {
            Target.set(owner, chosen);

            return false;
        }

        fn fillOf(read: ui.Reads(.{
            Disabled,
            Target.Owner,
            Theme,
            ui.Interaction,
        })) Color {
            const palette = read.get(Theme).palette();
            const touch = read.get(ui.Interaction);
            if (read.get(Disabled).on) return tokens.veil(palette.base, palette.base);

            return tokens.veil(
                palette.base,
                if (touch.pressed or std.meta.eql(Target.get(read.get(Target.Owner)), chosen))
                    palette.divider
                else if (touch.hovered)
                    palette.sunken
                else
                    palette.base,
            );
        }
    };
}

// item(.{ icon(.home), text("Home") })
//     .bind(at(App, "page"))
//     .value(.home)
pub fn item(comptime body: anytype) Item(body, void, {}, part.nothing, part.never, void) {
    return .{};
}

fn Group(comptime name: []const u8, comptime items: anytype) type {
    return struct {
        pub const is_group = true;

        pub const view = ui.column(.{
            caption(name)
                .color(tone(.subtle))
                .padding(ui.Insets.xy(space.m, 0)),
            ui.column(items)
                .gap(space.xs)
                .cross(.stretch),
        })
            .gap(space.s)
            .cross(.stretch);

        pub fn within(_: @This(), Shelf: type) Group(name, shelved(items, Shelf)) {
            return .{};
        }
    };
}

// group("Pages", .{ home, settings })
pub fn group(comptime name: []const u8, comptime items: anytype) Group(name, items) {
    return .{};
}
