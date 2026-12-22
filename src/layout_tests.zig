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

const Board = struct {
    carrying: bool = false,
    locked: bool = false,
    taps: u32 = 0,
    drops: u32 = 0,
    last: c.Drag = .{},
    over_target: bool = false,

    pub const view = c.themed(themeOf, ui.row(.{
        c.drag(ui.shape(.rectangle)
            .frame(.{
                .width = 80,
                .height = 40,
            })
            .onTap(tap))
            .bind(c.at(Board, "carrying"))
            .on(drop)
            .disable(isLocked),
        ui.shape(.rectangle)
            .frame(.{
                .width = 80,
                .height = 40,
            })
            .onHover(hoverTarget),
    })
        .gap(20));

    fn themeOf() c.Theme {
        return .{};
    }

    fn isLocked(self: *const Board) bool {
        return self.locked;
    }

    fn tap(self: *Board) void {
        self.taps += 1;
    }

    fn drop(self: *Board, carried: c.Drag) void {
        self.drops += 1;
        self.last = carried;
    }

    fn hoverTarget(self: *Board, hover: ui.input.Hover) void {
        self.over_target = hover.phase != .leave;
    }
};

const CarryValues = struct {
    offset: ui.Point,
    scale: ui.Scale,
};

fn carryOf(node: anytype) ?CarryValues {
    const Node = @TypeOf(node.*);
    if (comptime @hasField(Node, "values")) {
        const Values = @FieldType(Node, "values");
        if (comptime @hasField(Values, "offset") and @hasField(Values, "scale")) {
            return .{
                .offset = node.values.offset,
                .scale = node.values.scale,
            };
        }
    }
    if (comptime @hasField(Node, "children")) {
        inline for (0..node.children.len) |i|
            if (carryOf(&node.children[i])) |found| return found;
    }

    return null;
}

const DragScene = struct {
    rt: *Runtime,
    tree: ui.tree.Tree(Board),

    const size: ui.Extent = .{
        .width = 300,
        .height = 120,
    };

    fn init(board: Board) !DragScene {
        const rt = try std.testing.allocator.create(Runtime);
        rt.* = .init(std.testing.allocator);
        rt.now = 1;
        const scene: DragScene = .{
            .rt = rt,
            .tree = try .create(rt, board),
        };
        scene.settle();

        return scene;
    }

    fn deinit(self: DragScene) void {
        self.tree.destroy();
        self.rt.deinit();
        std.testing.allocator.destroy(self.rt);
    }

    fn step(self: DragScene, seconds: f64) void {
        self.rt.now += seconds;
        _ = self.tree.update(size);
    }

    fn settle(self: DragScene) void {
        _ = self.tree.update(size);
        self.rt.now += 2;
        _ = self.tree.update(size);
    }

    fn carried(self: DragScene) CarryValues {
        return carryOf(&self.tree.region.node).?;
    }
};

test "a dragged view follows the pointer, shrinks while held, and returns on drop" {
    const scene: DragScene = try .init(.{});
    defer scene.deinit();

    const start: ui.Point = .{
        .x = 20,
        .y = 20,
    };
    const to: ui.Point = .{
        .x = 130,
        .y = 30,
    };

    scene.rt.events.button(.{
        .phase = .down,
        .at = start,
    });
    _ = scene.tree.update(DragScene.size);
    try std.testing.expect(!scene.tree.state().carrying);

    scene.rt.events.pointerMoved(.{
        .x = 28,
        .y = 20,
    });
    scene.rt.events.pointerMoved(to);
    _ = scene.tree.update(DragScene.size);
    try std.testing.expect(scene.tree.state().carrying);
    try std.testing.expect(scene.tree.state().over_target);
    try std.testing.expectEqual(to.minus(start), scene.carried().offset);

    scene.step(0.02);
    try std.testing.expect(scene.carried().scale.by < 1);

    scene.settle();
    try std.testing.expectApproxEqAbs(@as(f32, 0.95), scene.carried().scale.by, 0.001);

    scene.rt.events.button(.{
        .phase = .up,
        .at = to,
    });
    _ = scene.tree.update(DragScene.size);
    try std.testing.expect(!scene.tree.state().carrying);
    try std.testing.expectEqual(@as(u32, 1), scene.tree.state().drops);
    try std.testing.expectEqual(@as(u32, 0), scene.tree.state().taps);
    try std.testing.expectEqual(start, scene.tree.state().last.start);
    try std.testing.expectEqual(to, scene.tree.state().last.at);
    try std.testing.expectEqual(to.minus(start), scene.tree.state().last.delta);

    scene.step(0.02);
    try std.testing.expect(scene.carried().offset.x > 0);
    try std.testing.expect(scene.carried().offset.x < to.x - start.x);

    scene.settle();
    try std.testing.expectEqual(ui.Point{}, scene.carried().offset);
    try std.testing.expectApproxEqAbs(@as(f32, 1), scene.carried().scale.by, 0.001);
}

test "a plain click inside drag still reaches onTap" {
    const scene: DragScene = try .init(.{});
    defer scene.deinit();

    const at: ui.Point = .{
        .x = 20,
        .y = 20,
    };
    scene.rt.events.button(.{
        .phase = .down,
        .at = at,
    });
    scene.rt.events.pointerMoved(.{
        .x = 22,
        .y = 20,
    });
    scene.rt.events.button(.{
        .phase = .up,
        .at = .{
            .x = 22,
            .y = 20,
        },
    });
    scene.settle();

    try std.testing.expectEqual(@as(u32, 1), scene.tree.state().taps);
    try std.testing.expectEqual(@as(u32, 0), scene.tree.state().drops);
    try std.testing.expect(!scene.tree.state().carrying);
}

test "Escape and window deactivation cancel a drag without dropping" {
    const scene: DragScene = try .init(.{});
    defer scene.deinit();

    const start: ui.Point = .{
        .x = 20,
        .y = 20,
    };
    const moved: ui.Point = .{
        .x = 60,
        .y = 20,
    };

    scene.rt.events.button(.{
        .phase = .down,
        .at = start,
    });
    scene.rt.events.pointerMoved(moved);
    _ = scene.tree.update(DragScene.size);
    try std.testing.expect(scene.tree.state().carrying);

    scene.rt.events.key(.{ .key = .escape });
    scene.rt.events.button(.{
        .phase = .up,
        .at = moved,
    });
    scene.settle();
    try std.testing.expect(!scene.tree.state().carrying);
    try std.testing.expectEqual(@as(u32, 0), scene.tree.state().drops);
    try std.testing.expectEqual(ui.Point{}, scene.carried().offset);

    scene.rt.events.button(.{
        .phase = .down,
        .at = start,
    });
    scene.rt.events.pointerMoved(moved);
    _ = scene.tree.update(DragScene.size);
    try std.testing.expect(scene.tree.state().carrying);

    scene.rt.events.activate(false);
    scene.settle();
    try std.testing.expect(!scene.tree.state().carrying);
    try std.testing.expectEqual(@as(u32, 0), scene.tree.state().drops);
}

test "a disabled drag does not pick up the view" {
    const scene: DragScene = try .init(.{ .locked = true });
    defer scene.deinit();

    const start: ui.Point = .{
        .x = 20,
        .y = 20,
    };
    scene.rt.events.button(.{
        .phase = .down,
        .at = start,
    });
    scene.rt.events.pointerMoved(.{
        .x = 40,
        .y = 20,
    });
    scene.rt.events.pointerMoved(.{
        .x = 80,
        .y = 20,
    });
    scene.rt.events.button(.{
        .phase = .up,
        .at = .{
            .x = 80,
            .y = 20,
        },
    });
    scene.settle();

    try std.testing.expect(!scene.tree.state().carrying);
    try std.testing.expectEqual(@as(u32, 0), scene.tree.state().drops);
    try std.testing.expectEqual(ui.Point{}, scene.carried().offset);
}

test "drag scale can be customized" {
    const custom = struct {
        pub const view = c.themed(themeOf, c.drag(ui.shape(.rectangle)
            .frame(.{
            .width = 60,
            .height = 40,
        }))
            .scale(0.9));

        fn themeOf() c.Theme {
            return .{};
        }
    };

    const rt = try std.testing.allocator.create(Runtime);
    defer std.testing.allocator.destroy(rt);
    rt.* = .init(std.testing.allocator);
    defer rt.deinit();
    rt.now = 1;

    const tree: ui.tree.Tree(custom) = try .create(rt, .{});
    defer tree.destroy();
    _ = tree.update(DragScene.size);

    rt.events.button(.{
        .phase = .down,
        .at = .{
            .x = 10,
            .y = 10,
        },
    });
    rt.events.pointerMoved(.{
        .x = 40,
        .y = 10,
    });
    _ = tree.update(DragScene.size);
    rt.now += 2;
    _ = tree.update(DragScene.size);

    try std.testing.expectApproxEqAbs(@as(f32, 0.9), carryOf(&tree.region.node).?.scale.by, 0.001);
}
