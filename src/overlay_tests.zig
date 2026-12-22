const std = @import("std");
const ui = @import("kumiki");
const Runtime = ui.runtime.Runtime;

const c = @import("root.zig");

const Menu = struct {
    open: bool = false,
    locked: bool = true,
    renamed: u32 = 0,
    removed: u32 = 0,
    pressed: u32 = 0,

    pub const view = c.themed(themeOf, ui.column(.{
        c.menu(c.button(.{c.icon(.hamburger_menu)}).on(c.flip(Menu, "open")), .{
            c.menuItem(.{c.text("Rename")})
                .on(rename),
            c.menuItem(.{c.text("Delete")})
                .on(remove)
                .disable(isLocked),
        })
            .bind(c.at(Menu, "open")),
        c.button(.{c.icon(.star)})
            .on(press),
    }));

    // Without fonts an item is only its padding, 12 high and 16 wide.
    // Nothing paints in a test, so the panel stays at the top left corner of
    // the window, 4 down for the gap, and holds its items 4 in.
    const anchor: ui.Point = .{
        .x = 18,
        .y = 18,
    };
    const rename_at: ui.Point = .{
        .x = 10,
        .y = 14,
    };
    const remove_at: ui.Point = .{
        .x = 10,
        .y = 26,
    };
    // On the button of the menu, beside the panel.
    const beside: ui.Point = .{
        .x = 34,
        .y = 30,
    };
    // On the second button.
    const behind: ui.Point = .{
        .x = 18,
        .y = 54,
    };

    fn themeOf() c.Theme {
        return .{};
    }

    fn isLocked(self: *const Menu) bool {
        return self.locked;
    }

    fn rename(self: *Menu) void {
        self.renamed += 1;
    }

    fn remove(self: *Menu) void {
        self.removed += 1;
    }

    fn press(self: *Menu) void {
        self.pressed += 1;
    }
};

const Scene = struct {
    rt: *Runtime,
    tree: ui.tree.Tree(Menu),

    const size: ui.Extent = .{
        .width = 300,
        .height = 200,
    };

    fn init() !Scene {
        const rt = try std.testing.allocator.create(Runtime);
        rt.* = .init(std.testing.allocator);
        const scene: Scene = .{
            .rt = rt,
            .tree = try .create(rt, .{}),
        };
        _ = scene.tree.update(size);

        return scene;
    }

    fn deinit(self: Scene) void {
        self.tree.destroy();
        self.rt.deinit();
        std.testing.allocator.destroy(self.rt);
    }

    fn menu(self: Scene) *Menu {
        return self.tree.state();
    }

    fn click(self: Scene, at: ui.Point) void {
        for ([_]ui.input.PointerPhase{
            .down,
            .up,
        }) |phase| {
            self.rt.events.button(.{
                .phase = phase,
                .at = at,
            });
            _ = self.tree.update(size);
        }
    }

    fn press(self: Scene, key: ui.input.Key) void {
        self.rt.events.key(.{ .key = key });
        _ = self.tree.update(size);
    }
};

test "an item runs and closes its menu" {
    const scene: Scene = try .init();
    defer scene.deinit();

    scene.click(Menu.anchor);
    try std.testing.expect(scene.menu().open);

    scene.click(Menu.rename_at);
    try std.testing.expectEqual(@as(u32, 1), scene.menu().renamed);
    try std.testing.expect(!scene.menu().open);
}

test "a disabled item neither runs nor closes" {
    const scene: Scene = try .init();
    defer scene.deinit();

    scene.click(Menu.anchor);
    scene.click(Menu.remove_at);
    try std.testing.expectEqual(@as(u32, 0), scene.menu().removed);
    try std.testing.expect(scene.menu().open);
}

test "a press outside closes the menu and reaches nothing behind" {
    const scene: Scene = try .init();
    defer scene.deinit();

    scene.click(Menu.anchor);
    scene.click(Menu.behind);
    try std.testing.expect(!scene.menu().open);
    try std.testing.expectEqual(@as(u32, 0), scene.menu().pressed);

    scene.click(Menu.behind);
    try std.testing.expectEqual(@as(u32, 1), scene.menu().pressed);

    scene.click(Menu.anchor);
    scene.click(Menu.beside);
    try std.testing.expect(!scene.menu().open);
    try std.testing.expectEqual(@as(u32, 0), scene.menu().renamed);
}

test "the keyboard opens the menu, picks an item and closes it" {
    const scene: Scene = try .init();
    defer scene.deinit();

    scene.press(.tab);
    scene.press(.enter);
    try std.testing.expect(scene.menu().open);

    scene.press(.escape);
    try std.testing.expect(!scene.menu().open);

    scene.press(.enter);
    scene.press(.tab);
    scene.press(.enter);
    try std.testing.expectEqual(@as(u32, 1), scene.menu().renamed);
    try std.testing.expect(!scene.menu().open);
}

const Sheet = struct {
    open: bool = true,
    pressed: u32 = 0,

    pub const view = c.themed(themeOf, ui.column(.{
        c.popup(
            c.button(.{c.icon(.star)})
                .on(press),
            c.text("Sheet"),
        )
            .bind(c.at(Sheet, "open"))
            .place(.center, .center)
            .tint(),
    }));

    // On the button, beside the panel, which stays at the top left corner
    // as nothing paints.
    const button: ui.Point = .{
        .x = 34,
        .y = 30,
    };

    fn themeOf() c.Theme {
        return .{};
    }

    fn press(self: *Sheet) void {
        self.pressed += 1;
    }
};

test "a press outside closes a tinted popup and the tint lets the next one through" {
    const size: ui.Extent = .{
        .width = 300,
        .height = 200,
    };
    const rt = try std.testing.allocator.create(Runtime);
    defer std.testing.allocator.destroy(rt);
    rt.* = .init(std.testing.allocator);
    defer rt.deinit();
    const tree: ui.tree.Tree(Sheet) = try .create(rt, .{});
    defer tree.destroy();
    _ = tree.update(size);

    for (0..2) |_| {
        for ([_]ui.input.PointerPhase{
            .down,
            .up,
        }) |phase| {
            rt.events.button(.{
                .phase = phase,
                .at = Sheet.button,
            });
            _ = tree.update(size);
        }
    }

    try std.testing.expect(!tree.state().open);
    try std.testing.expectEqual(@as(u32, 1), tree.state().pressed);
}
