const std = @import("std");
const ui = @import("kumiki");
const Runtime = ui.runtime.Runtime;

const c = @import("root.zig");

const Place = enum {
    home,
    settings,
};

const App = struct {
    place: Place = .home,
    open: bool = true,
    loads: u32 = 0,
    taps: u32 = 0,

    pub const view = c.themed(themeOf, c.scaffold(c.pages(placeOf, .{
        c.page(.{ui.shape(.rectangle)
            .frame(.{ .height = 2000 })
            .onTap(tap)}),
        c.page(.{ui.shape(.rectangle)
            .frame(.{ .height = 10 })}),
    }))
        .side(.{c.group("Pages", .{
            c.item(.{c.icon(.home)})
                .bind(c.at(App, "place"))
                .value(.home),
            c.item(.{c.icon(.settings)})
                .bind(c.at(App, "place"))
                .value(.settings)
                .on(load),
        })})
        .bind(c.at(App, "open")));

    fn themeOf() c.Theme {
        return .{};
    }

    fn placeOf(self: *const App) Place {
        return self.place;
    }

    fn load(self: *App) void {
        self.loads += 1;
    }

    fn tap(self: *App) void {
        self.taps += 1;
    }
};

const Scene = struct {
    rt: *Runtime,
    tree: ui.tree.Tree(App),
    size: ui.Extent,

    const wide: ui.Extent = .{
        .width = 900,
        .height = 400,
    };
    const narrow: ui.Extent = .{
        .width = 500,
        .height = 400,
    };

    // The second of the items. A text has no height here, as no font is
    // loaded.
    const settings_at: ui.Point = .{
        .x = 100,
        .y = 44,
    };

    fn init(app: App, size: ui.Extent) !Scene {
        const rt = try std.testing.allocator.create(Runtime);
        rt.* = .init(std.testing.allocator);
        rt.now = 1;
        const scene: Scene = .{
            .rt = rt,
            .tree = try .create(rt, app),
            .size = size,
        };
        scene.settle();

        return scene;
    }

    fn deinit(self: Scene) void {
        self.tree.destroy();
        self.rt.deinit();
        std.testing.allocator.destroy(self.rt);
    }

    fn settle(self: Scene) void {
        _ = self.tree.update(self.size);
        self.rt.now += 1;
        _ = self.tree.update(self.size);
        _ = self.tree.update(self.size);
    }

    fn click(self: Scene, at: ui.Point) void {
        self.rt.events.button(.{
            .phase = .down,
            .at = at,
        });
        self.rt.events.button(.{
            .phase = .up,
            .at = at,
        });
        self.settle();
    }

    fn press(self: Scene, key: ui.input.Key) void {
        self.rt.events.key(.{ .key = key });
        self.settle();
    }

    fn turn(self: Scene, lines: f32) void {
        self.rt.events.wheel(.{
            .y = lines,
            .at = .{
                .x = self.size.width - 100,
                .y = 200,
            },
            .lines = true,
        });
        self.settle();
    }
};

test "an item puts its value where it is bound and runs its action" {
    const scene: Scene = try .init(.{}, Scene.wide);
    defer scene.deinit();

    scene.click(Scene.settings_at);
    try std.testing.expectEqual(Place.settings, scene.tree.state().place);
    try std.testing.expectEqual(@as(u32, 1), scene.tree.state().loads);
    try std.testing.expect(scene.tree.state().open);
}

test "a floating sidebar closes after a choice" {
    const scene: Scene = try .init(.{}, Scene.narrow);
    defer scene.deinit();

    scene.click(Scene.settings_at);
    try std.testing.expectEqual(Place.settings, scene.tree.state().place);
    try std.testing.expect(!scene.tree.state().open);
}

test "a floating sidebar keeps the body behind it from the pointer" {
    const scene: Scene = try .init(.{}, Scene.narrow);
    defer scene.deinit();

    scene.click(.{
        .x = 100,
        .y = 300,
    });
    try std.testing.expect(scene.tree.state().open);

    const beside: ui.Point = .{
        .x = 400,
        .y = 300,
    };
    scene.click(beside);
    try std.testing.expect(!scene.tree.state().open);
    try std.testing.expectEqual(@as(u32, 0), scene.tree.state().taps);

    scene.click(beside);
    try std.testing.expectEqual(@as(u32, 1), scene.tree.state().taps);
}

test "Escape closes the sidebar only while it floats" {
    const docked: Scene = try .init(.{}, Scene.wide);
    defer docked.deinit();
    docked.press(.escape);
    try std.testing.expect(docked.tree.state().open);

    const floating: Scene = try .init(.{}, Scene.narrow);
    defer floating.deinit();
    floating.press(.escape);
    try std.testing.expect(!floating.tree.state().open);
}

fn offsetOf(scene: Scene) f32 {
    return scrolled(&scene.tree.region.node).?;
}

fn scrolled(node: anytype) ?f32 {
    const Node = @TypeOf(node.*);
    if (comptime @hasField(Node, "state")) {
        if (comptime @hasField(@FieldType(Node, "state"), "stirred")) return node.state.top();
    }
    if (comptime @hasField(Node, "children")) {
        inline for (0..node.children.len) |i|
            if (scrolled(&node.children[i])) |found| return found;
    }

    return null;
}

test "the wheel with Ctrl is left to the views around" {
    const scene: Scene = try .init(.{}, Scene.wide);
    defer scene.deinit();

    scene.rt.events.wheel(.{
        .y = -2,
        .at = .{
            .x = scene.size.width - 100,
            .y = 200,
        },
        .lines = true,
        .modifiers = .{ .ctrl = true },
    });
    scene.settle();
    try std.testing.expectEqual(@as(f32, 0), offsetOf(scene));
}

test "the wheel and the keys scroll within the content" {
    const scene: Scene = try .init(.{}, Scene.wide);
    defer scene.deinit();

    const end = 2000 + 2 * c.space.page - (Scene.wide.height - c.tokens.height - 2 * c.space.s);
    scene.turn(-2);
    try std.testing.expectEqual(@as(f32, 160), offsetOf(scene));
    scene.press(.end);
    try std.testing.expectEqual(end, offsetOf(scene));
    scene.turn(-1);
    try std.testing.expectEqual(end, offsetOf(scene));
    scene.press(.home);
    try std.testing.expectEqual(@as(f32, 0), offsetOf(scene));
}

test "a page that fits does not scroll and starts at the top" {
    const scene: Scene = try .init(.{}, Scene.wide);
    defer scene.deinit();

    scene.press(.end);
    scene.click(Scene.settings_at);
    try std.testing.expectEqual(@as(f32, 0), offsetOf(scene));
    scene.turn(-2);
    try std.testing.expectEqual(@as(f32, 0), offsetOf(scene));
}
