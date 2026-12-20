package flock

import "core:fmt"
import "core:strings"
import rl "vendor:raylib"

// #region Colors
BACKGROUND_MAIN: rl.Color : {0xDD, 0xDD, 0xDD, 0xFF}
BACKGROUND_MENU_ITEM: rl.Color : {0xBB, 0xBB, 0xBB, 0xFF}
// #endregion

input: [dynamic]u8
input_cursor: int

font_data := #load("assets/font.ttf")

IsKeyPressedRepeat :: proc(key: rl.KeyboardKey) -> bool {
	return rl.IsKeyPressed(key) || rl.IsKeyPressedRepeat(key)
}

// #region Commands
command_help :: proc() {
	fmt.println("help command")
}
// #endregion

// #region Menu item
Command :: struct {
	fn: proc(),
}

MenuItemKind :: union {
	Command,
}

MenuItem :: struct {
	name: string,
	as:   MenuItemKind,
}

menu_items: []MenuItem = {{"help", Command{command_help}}}
menu_item_cursor: int
// #endregion

main :: proc() {
	rl.InitWindow(512, 600, "flock")
	defer rl.CloseWindow()

	font := rl.LoadFontFromMemory(
		".ttf",
		raw_data(font_data),
		auto_cast (len(font_data)),
		37,
		{},
		0,
	)
	defer rl.UnloadFont(font)

	width_of_one_character := rl.MeasureTextEx(font, " ", 37, 0).x

	characters_in_one_line: int = int(f32(rl.GetScreenWidth()) / width_of_one_character)

	for !rl.WindowShouldClose() {
		free_all(context.temp_allocator)

		if input_cursor >= len(input) do input_cursor = len(input)
		if input_cursor < 0 do input_cursor = 0

		if menu_item_cursor >= len(menu_items) do menu_item_cursor = len(menu_items) - 1
		if menu_item_cursor < 0 do menu_item_cursor = 0

		rl.BeginDrawing()
		defer rl.EndDrawing()

		rl.ClearBackground(BACKGROUND_MAIN)

		// Draw text input
		{
			top_left := rl.Vector2{0, 0}

			chunk := (input_cursor - 1) / characters_in_one_line
			start_at := chunk * characters_in_one_line

			s := strings.clone_to_cstring(string(input[start_at:]), context.temp_allocator)
			rl.DrawTextEx(font, s, top_left, 37, 0, rl.BLACK)

			cursor_from_start := input_cursor - start_at
			cursor_pos :=
				top_left + rl.Vector2{f32(cursor_from_start) * width_of_one_character - 1, 0}

			rl.DrawRectangleV(cursor_pos, {2, 37}, rl.BLACK)

			rl.DrawRectangleV(
				top_left + rl.Vector2{0, 37},
				rl.Vector2{auto_cast (rl.GetScreenWidth()), 1},
				rl.BLACK,
			)
		}

		// Draw menu items
		y := rl.Vector2{0, 37}
		for it in menu_items {
			name := strings.clone_to_cstring(it.name, context.temp_allocator)

			rl.DrawRectangleV(y, {auto_cast (rl.GetScreenWidth()), 37}, BACKGROUND_MENU_ITEM)
			rl.DrawTextEx(font, name, y, 37, 0, rl.BLACK)
		}

		// INput handling
		if IsKeyPressedRepeat(rl.KeyboardKey.BACKSPACE) {
			if len(input) > 0 {
				ordered_remove(&input, input_cursor - 1)
				input_cursor -= 1
			}
		} else if IsKeyPressedRepeat(rl.KeyboardKey.LEFT) {
			input_cursor -= 1
		} else if IsKeyPressedRepeat(rl.KeyboardKey.RIGHT) {
			input_cursor += 1
		} else if IsKeyPressedRepeat(rl.KeyboardKey.ENTER) {
			menu_item := menu_items[menu_item_cursor]

			fmt.println(menu_item)
			switch v in menu_item.as {
			case Command:
				v.fn()
			}
		} else {
			char := rl.GetCharPressed()
			if char != 0 && char < 255 {
				inject_at(&input, input_cursor, cast(u8)char)
				input_cursor += 1
			}
		}
	}
}
