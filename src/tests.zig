const std = @import("std");
const ui = @import("kumiki");
const Runtime = ui.runtime.Runtime;

const c = @import("root.zig");
const light = c.tokens.light;

const Plan = enum {
    monthly,
    yearly,
};

const Form = struct {
    presses: u32 = 0,
    changes: u32 = 0,
    locked: bool = false,
    bold: bool = false,
    agreed: bool = false,
    notify: bool = false,
    plan: Plan = .monthly,
    dark: bool = false,

    pub const view = c.themed(themeOf, ui.column(.{
        c.button(.{c.icon(.diskette)})
            .on(press)
            .disable(isLocked),
        c.toggleButton(.{c.icon(.star)})
            .bind(c.at(Form, "bold"))
            .on(change),
        c.check(.{})
            .bind(c.at(Form, "agreed"))
            .on(change),
        c.toggle(.{})
            .bind(c.at(Form, "notify")),
        c.radio(.{})
            .bind(c.at(Form, "plan"))
            .value(.yearly),
        c.divider(),
    }));

    const button_y = 10;
    const toggle_button_y = 46;
    const check_y = 82;
    const toggle_y = 102;
    const radio_y = 126;

    fn themeOf(self: *const Form) c.Theme {
        return .{ .mode = if (self.dark) .dark else .light };
    }

    fn isLocked(self: *const Form) bool {
        return self.locked;
    }

    fn press(self: *Form) void {
        self.presses += 1;
    }

    fn change(self: *Form) void {
        self.changes += 1;
    }
};

const Scene = struct {
    rt: *Runtime,
    tree: ui.tree.Tree(Form),

    const size: ui.Extent = .{
        .width = 200,
        .height = 200,
    };

    fn init(form: Form) !Scene {
        const rt = try std.testing.allocator.create(Runtime);
        rt.* = .init(std.testing.allocator);
        const tree: ui.tree.Tree(Form) = try .create(rt, form);
        _ = tree.update(size);

        return .{
            .rt = rt,
            .tree = tree,
        };
    }

    fn deinit(self: Scene) void {
        self.tree.destroy();
        self.rt.deinit();
        std.testing.allocator.destroy(self.rt);
    }

    fn click(self: Scene, y: f32) void {
        const at: ui.Point = .{
            .x = 10,
            .y = y,
        };
        self.rt.events.button(.{
            .phase = .down,
            .at = at,
        });
        _ = self.tree.update(size);
        self.rt.events.button(.{
            .phase = .up,
            .at = at,
        });
        self.settle();
    }

    fn settle(self: Scene) void {
        _ = self.tree.update(size);
        self.rt.now += 1;
        _ = self.tree.update(size);
    }

    fn column(self: Scene) @TypeOf(&self.tree.region.node.children[0].children[0].children[0]) {
        return &self.tree.region.node.children[0].children[0].children[0];
    }
};

test "a button runs on a click and on Enter" {
    const scene: Scene = try .init(.{});
    defer scene.deinit();

    scene.click(Form.button_y);
    scene.rt.events.key(.{ .key = .enter });

    try std.testing.expectEqual(@as(u32, 2), scene.tree.state().presses);
}

test "a disabled button does not run" {
    const scene: Scene = try .init(.{ .locked = true });
    defer scene.deinit();

    scene.click(Form.button_y);
    try std.testing.expectEqual(@as(u32, 0), scene.tree.state().presses);
}

test "a button of an icon is square" {
    const scene: Scene = try .init(.{});
    defer scene.deinit();

    const size = ui.layout.boxOf(&scene.column().children[0]).size;
    try std.testing.expectEqual(c.tokens.height, size.width);
    try std.testing.expectEqual(c.tokens.height, size.height);
}

test "a button is as high as its size" {
    const Sized = struct {
        pub const view = c.themed(themeOf, ui.row(.{
            c.button(.{c.icon(.star)})
                .size(28),
            c.button(.{c.text("Save")})
                .size(28),
            c.toggleButton(.{c.text("Bold")})
                .bind(c.at(@This(), "on"))
                .size(48),
        }));

        on: bool = false,

        fn themeOf() c.Theme {
            return .{};
        }
    };

    const rt = try std.testing.allocator.create(Runtime);
    defer std.testing.allocator.destroy(rt);
    rt.* = .init(std.testing.allocator);
    defer rt.deinit();

    const tree: ui.tree.Tree(Sized) = try .create(rt, .{});
    defer tree.destroy();
    _ = tree.update(Scene.size);

    const row = &tree.region.node.children[0].children[0].children[0];
    const square = ui.layout.boxOf(&row.children[0]).size;
    try std.testing.expectEqual(@as(f32, 28), square.width);
    try std.testing.expectEqual(@as(f32, 28), square.height);
    try std.testing.expectEqual(@as(f32, 28), ui.layout.boxOf(&row.children[1]).size.height);
    try std.testing.expectEqual(@as(f32, 48), ui.layout.boxOf(&row.children[2]).size.height);
}

test "a control changes what it is bound to, then runs its action" {
    const scene: Scene = try .init(.{});
    defer scene.deinit();

    scene.click(Form.toggle_button_y);
    scene.click(Form.check_y);
    scene.click(Form.toggle_y);
    scene.click(Form.radio_y);

    const form = scene.tree.state();
    try std.testing.expect(form.bold);
    try std.testing.expect(form.agreed);
    try std.testing.expect(form.notify);
    try std.testing.expectEqual(Plan.yearly, form.plan);
    try std.testing.expectEqual(@as(u32, 2), form.changes);
}

test "every control is one stop of the focus" {
    const scene: Scene = try .init(.{});
    defer scene.deinit();

    for (0..3) |_| scene.rt.events.key(.{ .key = .tab });
    scene.rt.events.key(.{ .key = .space });

    try std.testing.expect(scene.tree.state().agreed);
}

test "a divider in a column is as wide as the column" {
    const scene: Scene = try .init(.{});
    defer scene.deinit();

    const size = ui.layout.boxOf(&scene.column().children[5]).size;
    try std.testing.expectEqual(@as(f32, 200), size.width);
    try std.testing.expectEqual(c.tokens.line, size.height);
}

test "the ink follows the part" {
    const Label = struct {
        on: bool = false,

        const Self = @This();

        pub const view = c.themed(themeOf, c.toggleButton(.{c.text("Bold")})
            .bind(c.at(Self, "on")));

        fn themeOf() c.Theme {
            return .{};
        }
    };

    const rt = try std.testing.allocator.create(Runtime);
    defer std.testing.allocator.destroy(rt);
    rt.* = .init(std.testing.allocator);
    defer rt.deinit();

    const tree: ui.tree.Tree(Label) = try .create(rt, .{});
    defer tree.destroy();
    _ = tree.update(Scene.size);

    const button = &tree.region.node.children[0].children[0].children[0];
    const ink = &button.children[0].children[0].state;
    try std.testing.expectEqual(light.text, ink.color);

    tree.state().on = true;
    tree.region.header.mark(&ui.tree.Site(Label, void, 0).masks.owner[0]);
    _ = tree.update(Scene.size);
    try std.testing.expectEqual(light.ink, ink.color);
}
