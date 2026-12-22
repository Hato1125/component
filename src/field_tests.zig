const std = @import("std");
const ui = @import("kumiki");
const Runtime = ui.runtime.Runtime;

const c = @import("root.zig");

const Form = struct {
    name: c.Editor = .{},
    note: c.Editor = .{},
    saved: u32 = 0,

    pub const view = c.themed(themeOf, ui.column(.{
        c.field("Name")
            .bind(c.at(Form, "name"))
            .on(save),
        c.field("Note")
            .bind(c.at(Form, "note")),
    })
        .cross(.stretch));

    const name_at: ui.Point = .{
        .x = 20,
        .y = 18,
    };

    fn themeOf() c.Theme {
        return .{};
    }

    fn save(self: *Form) void {
        self.saved += 1;
    }
};

const Scene = struct {
    rt: *Runtime,
    tree: ui.tree.Tree(Form),
    time: f64 = 0,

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

    fn form(self: Scene) *Form {
        return self.tree.state();
    }

    // Presses the button a second after the last press, or at once.
    fn click(self: *Scene, at: ui.Point, soon: bool) void {
        self.time += if (soon) 0.1 else 1;
        for ([_]ui.input.PointerPhase{
            .down,
            .up,
        }) |phase| {
            self.rt.events.button(.{
                .phase = phase,
                .at = at,
                .time = self.time,
            });
            _ = self.tree.update(size);
        }
    }

    fn typeIn(self: Scene, text: []const u8) void {
        self.rt.events.text(.{ .text = text });
        _ = self.tree.update(size);
    }

    fn compose(self: Scene, text: []const u8) void {
        self.rt.events.text(.{
            .text = text,
            .composing = true,
        });
        _ = self.tree.update(size);
    }

    fn press(self: Scene, key: ui.input.Key, modifiers: ui.input.Modifiers) void {
        self.rt.events.key(.{
            .key = key,
            .modifiers = modifiers,
        });
        _ = self.tree.update(size);
    }

    fn expectName(self: Scene, wanted: []const u8) !void {
        try std.testing.expectEqualStrings(wanted, self.form().name.text());
    }
};

const ctrl: ui.input.Modifiers = .{ .ctrl = true };
const ctrl_shift: ui.input.Modifiers = .{
    .ctrl = true,
    .shift = true,
};

test "a field takes what is typed once it has the focus" {
    var scene: Scene = try .init();
    defer scene.deinit();

    scene.typeIn("lost");
    try scene.expectName("");

    scene.click(Form.name_at, false);
    try std.testing.expect(scene.rt.events.isTyping());
    scene.typeIn("hello wor");
    scene.typeIn("ld");
    scene.press(.arrow_left, ctrl);
    scene.press(.backspace, .{});
    scene.typeIn("_");
    try scene.expectName("hello_world");

    scene.press(.enter, .{});
    try std.testing.expectEqual(1, scene.form().saved);

    scene.press(.tab, .{});
    scene.typeIn("next");
    try std.testing.expectEqualStrings("next", scene.form().note.text());
    try scene.expectName("hello_world");

    scene.press(.escape, .{});
    try std.testing.expect(!scene.rt.events.isTyping());
}

test "a field copies, cuts, pastes and undoes with the keys" {
    var scene: Scene = try .init();
    defer scene.deinit();

    scene.click(Form.name_at, false);
    scene.typeIn("one two");
    scene.press(.a, ctrl);
    scene.press(.c, ctrl);
    try std.testing.expectEqualStrings("one two", scene.rt.paste());

    scene.press(.backspace, ctrl);
    scene.press(.v, ctrl);
    scene.press(.v, ctrl);
    try scene.expectName("one twoone two");

    scene.press(.home, .{});
    scene.press(.arrow_right, ctrl_shift);
    scene.press(.x, ctrl);
    try std.testing.expectEqualStrings("one", scene.rt.paste());
    try scene.expectName(" twoone two");

    scene.press(.z, ctrl);
    try scene.expectName("one twoone two");
    scene.press(.z, ctrl);
    try scene.expectName("one two");
    scene.press(.z, ctrl_shift);
    scene.press(.y, ctrl);
    try scene.expectName(" twoone two");
}

test "what the input method composes goes in only when it is committed" {
    var scene: Scene = try .init();
    defer scene.deinit();

    scene.click(Form.name_at, false);
    scene.typeIn("東京");
    scene.compose("たわー");
    scene.press(.backspace, .{});
    try scene.expectName("東京");

    scene.compose("");
    scene.compose("タワ");
    scene.typeIn("タワー");
    try scene.expectName("東京タワー");
}

test "a double click selects a word and a third click the whole line" {
    var scene: Scene = try .init();
    defer scene.deinit();

    scene.click(Form.name_at, false);
    scene.typeIn("first second");
    scene.click(Form.name_at, true);
    try std.testing.expectEqualStrings("first", scene.form().name.selected());

    scene.click(Form.name_at, true);
    try std.testing.expectEqualStrings("first second", scene.form().name.selected());

    scene.click(Form.name_at, false);
    try std.testing.expect(scene.form().name.selection().isEmpty());
}
