const ui = @import("kumiki");

const ghostButton = @import("../control/button.zig").ghostButton;
const icon = @import("../display/icon.zig").icon;
const scroll = @import("scroll.zig").scroll;
const sidebar = @import("sidebar.zig").sidebar;
const tokens = @import("../design/tokens.zig");
const space = tokens.space;
const Theme = tokens.Theme;

fn baseOf(read: ui.Reads(.{Theme})) ui.gfx.Color {
    return read.get(Theme).palette().base;
}

fn ends(comptime start: anytype, comptime end: anytype) @TypeOf(ui.row(.{
    ui.row(start).flex(1),
    ui.row(end),
}).padding(0)) {
    return ui.row(.{
        ui.row(start)
            .gap(space.s)
            .cross(.center)
            .flex(1),
        ui.row(end)
            .gap(space.s)
            .cross(.center),
    })
        .gap(space.s)
        .cross(.center)
        .padding(space.s);
}

fn Scaffold(
    comptime content: anytype,
    comptime start: anytype,
    comptime end: anytype,
    comptime items: anytype,
    Target: type,
) type {
    return struct {
        const Self = @This();

        const sided = items.len > 0;

        const opener = if (sided)
            .{
                ghostButton(.{icon(.hamburger_menu)})
                    .on(flip),
            }
        else
            .{};

        const body = ui.modifiers.flex(scroll(.{content}), 1);

        const paper = if (opener.len + start.len + end.len > 0)
            ui.column(.{
                ends(opener ++ start, end),
                body,
            })
                .cross(.stretch)
        else
            body;

        pub const view = if (!sided)
            paper
                .bg(ui.animate(baseOf, tokens.motion))
        else if (Target == void)
            @compileError("a scaffold with .side needs .bind")
        else
            ui.modifiers.bg(
                sidebar(items, paper)
                    .bind(Target{}),
                ui.animate(baseOf, tokens.motion),
            );

        pub fn bar(
            _: Self,
            comptime at_start: anytype,
            comptime at_end: anytype,
        ) Scaffold(content, at_start, at_end, items, Target) {
            return .{};
        }

        pub fn side(_: Self, comptime to: anytype) Scaffold(content, start, end, to, Target) {
            return .{};
        }

        pub fn bind(_: Self, comptime to: anytype) Scaffold(content, start, end, items, @TypeOf(to)) {
            return .{};
        }

        fn flip(owner: *Target.Owner) void {
            Target.set(owner, !Target.get(owner));
        }
    };
}

// The frame of a window: `content` that scrolls, a bar above it, and a
// sidebar that a button in the bar opens and closes.
//
// scaffold(content)
//     .bar(.{h3("Notes")}, .{ghostButton(.{icon(.moon)})})
//     .side(.{group("Pages", .{ ... })})
//     .bind(at(App, "sidebar"))
pub fn scaffold(comptime content: anytype) Scaffold(content, .{}, .{}, .{}, void) {
    return .{};
}
