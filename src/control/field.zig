const std = @import("std");
const ui = @import("kumiki");
const Border = ui.gfx.Border;
const Color = ui.gfx.Color;

const Editor = @import("Editor.zig");
const ink = @import("../shared/ink.zig");
const line_zig = @import("line.zig");
const part = @import("../shared/part.zig");
const tokens = @import("../design/tokens.zig");
const Theme = tokens.Theme;

// The longest text that an input method composes, in bytes.
const max_composing = 256;
const inset = tokens.space.m;
const stretching = true;
const seizing = true;
const waiting = false;

// What a drag selects, after the press that started it.
const Grip = enum {
    characters,
    none,
    words,
};

// The text with what the input method composes in place of the selection.
const Shown = struct {
    text: []const u8,
    caret: usize,
    composing: ?Editor.Range,
};

fn Field(
    comptime placeholder: []const u8,
    Target: type,
    comptime action: anytype,
    comptime focusing: bool,
    comptime height: f32,
) type {
    return struct {
        // How far the text is moved to the left, to keep the caret in sight.
        scroll: f32 = 0,
        // Of the text, inside the padding.
        width: f32 = 0,
        composing: [max_composing]u8 = undefined,
        composing_len: usize = 0,
        // Within what is composed.
        composing_caret: usize = 0,
        grip: Grip = .none,
        // The word that a double click selected, for a drag to go on from.
        grabbed: Editor.Range = .{
            .start = 0,
            .end = 0,
        },

        const Self = @This();

        const body = line_zig.line(lookOf)
            .padding(ui.Insets.xy(inset, 0))
            .frame(.{ .height = height });

        // The handler of the text comes first, so that it is the one with
        // the focus, which makes the input method work.
        pub const view = if (Target == void)
            @compileError("a field needs .bind")
        else
            part.part(part.never, ink.plain, part.outlined(body, fillOf, edgeOf, tokens.radius.m)
                .onPointer(point)
                .onInput(typed)
                .onKey(press)
                .onSize(fit)
                .onShortcut(.{.enter}, action));

        pub fn bind(_: Self, comptime to: anytype) Field(placeholder, @TypeOf(to), action, focusing, height) {
            return .{};
        }

        // Runs `to` on Enter.
        pub fn on(_: Self, comptime to: anytype) Field(placeholder, Target, to, focusing, height) {
            return .{};
        }

        // Takes the focus when it comes into sight.
        pub fn autofocus(_: Self) Field(placeholder, Target, action, seizing, height) {
            return .{};
        }

        pub fn size(_: Self, comptime to: f32) Field(placeholder, Target, action, focusing, to) {
            return .{};
        }

        fn shownOf(self: *const Self, editor: *const Editor, cx: ui.Context) Shown {
            return shown(editor, self.composing[0..self.composing_len], self.composing_caret, cx);
        }

        fn lookOf(self: *const Self, read: ui.Reads(.{
            Target.Owner,
            Theme,
            ui.Interaction,
        }), cx: ui.Context) line_zig.Look {
            const editor = Target.of(read.get(Target.Owner));
            const palette = read.get(Theme).palette();
            const focused = read.get(ui.Interaction).focused;
            // What is composed goes with the focus.
            const now = if (focused) self.shownOf(editor, cx) else shown(editor, "", 0, cx);

            return .{
                .text = now.text,
                .placeholder = placeholder,
                .selection = if (now.composing == null) editor.selection() else .{
                    .start = now.caret,
                    .end = now.caret,
                },
                .caret = now.caret,
                .composing = now.composing,
                .scroll = self.scroll,
                .focused = focused,
                .ink = palette.text,
                .hint = palette.subtle,
                .mark = if (focused) palette.accent.alpha(0.2) else palette.divider,
            };
        }

        fn fillOf(read: ui.Reads(.{Theme})) Color {
            return read.get(Theme).palette().base;
        }

        fn edgeOf(read: ui.Reads(.{
            Theme,
            ui.Interaction,
        })) Border {
            const palette = read.get(Theme).palette();

            return .{
                .width = tokens.line,
                .color = if (read.get(ui.Interaction).focused) palette.accent else palette.border,
            };
        }

        // Moves the text so that the caret stays in sight.
        fn follow(self: *Self, editor: *const Editor, cx: ui.Context) void {
            const now = self.shownOf(editor, cx);
            const laid = line_zig.shape(cx.rt, now.text);
            defer if (laid) |layout| cx.rt.texts.?.destroy(layout);

            const caret = line_zig.xOf(laid, now.caret);
            const room = @max(self.width - line_zig.caret_width, 0);
            const widest = if (laid) |layout| layout.width else 0;
            if (caret - self.scroll > room) self.scroll = caret - room;
            if (caret < self.scroll) self.scroll = caret;
            self.scroll = std.math.clamp(self.scroll, 0, @max(widest - room, 0));
        }

        fn indexAt(self: *const Self, editor: *const Editor, x: f32, cx: ui.Context) usize {
            const laid = line_zig.shape(cx.rt, editor.text()) orelse return 0;
            defer cx.rt.texts.?.destroy(laid);

            return laid.indexAt(x - inset + self.scroll, 0);
        }

        fn point(self: *Self, pointer: ui.input.Pointer, write: ui.Writes(.{Target.Owner}), cx: ui.Context) bool {
            if (pointer.button != .left) return false;

            const editor = Target.of(write.get(Target.Owner));
            switch (pointer.phase) {
                .down => self.grab(editor, pointer, cx),
                .move => {
                    if (!pointer.down or self.grip == .none) return false;
                    self.drag(editor, self.indexAt(editor, pointer.at.x, cx));
                },
                .up, .cancel => self.grip = .none,
            }
            self.follow(editor, cx);

            return true;
        }

        fn grab(self: *Self, editor: *Editor, pointer: ui.input.Pointer, cx: ui.Context) void {
            const at = self.indexAt(editor, pointer.at.x, cx);
            self.composing_len = 0;

            switch (pointer.clicks) {
                1 => {
                    editor.place(at, pointer.modifiers.shift);
                    self.grip = .characters;
                },
                2 => {
                    self.grabbed = editor.wordAt(at);
                    editor.select(self.grabbed.start, self.grabbed.end);
                    self.grip = .words;
                },
                else => {
                    editor.selectAll();
                    self.grip = .none;
                },
            }
        }

        fn drag(self: *const Self, editor: *Editor, at: usize) void {
            if (self.grip == .characters) return editor.place(at, stretching);

            const word = editor.wordAt(at);
            const grabbed = self.grabbed;
            if (word.start < grabbed.start)
                editor.select(grabbed.end, word.start)
            else
                editor.select(grabbed.start, @max(word.end, grabbed.end));
        }

        fn typed(self: *Self, typing: ui.input.TextInput, write: ui.Writes(.{Target.Owner}), cx: ui.Context) void {
            const editor = Target.of(write.get(Target.Owner));
            if (!typing.composing) {
                self.composing_len = 0;
                editor.insert(typing.text);

                return self.follow(editor, cx);
            }

            const kept = fitting(typing.text, max_composing);
            @memcpy(self.composing[0..kept], typing.text[0..kept]);
            self.composing_len = kept;
            self.composing_caret = if (typing.cursor) |cursor| @min(cursor.start, kept) else kept;
            self.follow(editor, cx);
        }

        fn press(self: *Self, key: ui.input.KeyPress, write: ui.Writes(.{Target.Owner}), cx: ui.Context) bool {
            if (key.phase == .up or self.composing_len > 0) return false;

            const editor = Target.of(write.get(Target.Owner));
            if (!edit(editor, key, cx)) return false;

            self.follow(editor, cx);

            return true;
        }

        fn fit(self: *Self, given: ui.Extent, read: ui.Reads(.{Target.Owner}), cx: ui.Context) void {
            if (focusing and self.width == 0) cx.focus();

            self.width = given.width - 2 * inset;
            self.follow(Target.of(read.get(Target.Owner)), cx);
        }
    };
}

fn shown(editor: *const Editor, composing: []const u8, caret: usize, cx: ui.Context) Shown {
    const content = editor.text();
    const range = editor.selection();
    if (composing.len == 0) return .{
        .text = cx.print("{s}", .{content}),
        .caret = editor.caret,
        .composing = null,
    };

    return .{
        .text = cx.print("{s}{s}{s}", .{
            content[0..range.start],
            composing,
            content[range.end..],
        }),
        .caret = range.start + caret,
        .composing = .{
            .start = range.start,
            .end = range.start + composing.len,
        },
    };
}

// Takes the keys that move the caret, erase, and go to the clipboard and the
// history. The others go on to the views around, ↑ and ↓ among them, for a
// list below the field to follow.
fn edit(editor: *Editor, key: ui.input.KeyPress, cx: ui.Context) bool {
    const held = key.modifiers;
    const extend = held.shift;
    const unit: Editor.Unit = if (held.ctrl) .word else .character;

    switch (key.key) {
        .arrow_left => editor.move(.backward, unit, extend),
        .arrow_right => editor.move(.forward, unit, extend),
        .home => editor.move(.backward, .whole, extend),
        .end => editor.move(.forward, .whole, extend),
        .backspace => editor.erase(.backward, unit),
        .delete => editor.erase(.forward, unit),
        else => return held.ctrl and !held.alt and command(editor, key, cx),
    }

    return true;
}

fn command(editor: *Editor, key: ui.input.KeyPress, cx: ui.Context) bool {
    switch (key.key) {
        .a => editor.selectAll(),
        .c => if (!editor.selection().isEmpty()) cx.copy(editor.selected()),
        .x => if (!editor.selection().isEmpty()) {
            cx.copy(editor.selected());
            editor.erase(.backward, .character);
        },
        .v => editor.paste(cx.paste()),
        .y => editor.redo(),
        .z => if (key.modifiers.shift) editor.redo() else editor.undo(),
        else => return false,
    }

    return true;
}

// How much of `text` fits in `room` bytes without cutting a character.
fn fitting(text: []const u8, room: usize) usize {
    if (text.len <= room) return text.len;

    var end = room;
    while (end > 0 and text[end] & 0xc0 == 0x80) end -= 1;

    return end;
}

// A field of one line. The text is an `Editor` that `.bind` names.
//
// field("Name")
//     .bind(at(Form, "name"))
//     .on(save)
pub fn field(comptime placeholder: []const u8) Field(placeholder, void, part.nothing, waiting, tokens.height) {
    return .{};
}
