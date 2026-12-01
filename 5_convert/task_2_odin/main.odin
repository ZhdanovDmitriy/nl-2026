package main

import "core:fmt"
import "core:os"
import "core:strings"

parse_uint :: proc(s: string) -> (int, bool) {
	if len(s) == 0 {
		return 0, false
	}
	value := 0
	for c in s {
		if c < '0' || c > '9' {
			return 0, false
		}
		value = value * 10 + int(c - '0')
	}
	return value, true
}

piece_glyph :: proc(p: rune) -> string {
	switch p {
	case 'K':
		return "♔"
	case 'Q':
		return "♕"
	case 'R':
		return "♖"
	case 'B':
		return "♗"
	case 'N':
		return "♘"
	case 'P':
		return "♙"
	case 'k':
		return "♚"
	case 'q':
		return "♛"
	case 'r':
		return "♜"
	case 'b':
		return "♝"
	case 'n':
		return "♞"
	case 'p':
		return "♟"
	}
	return ""
}

parse_fen :: proc(fen: string) -> (board: [8][8]rune, side: rune, ok: bool, field: string, reason: string) {
	fields := strings.fields(fen)
	defer delete(fields)
	if len(fields) != 6 {
		return board, 0, false, "fen", "expected 6 fields"
	}

	ranks := strings.split(fields[0], "/")
	defer delete(ranks)
	if len(ranks) != 8 {
		return board, 0, false, "board", "expected 8 ranks"
	}
	for rank_text, rank_index in ranks {
		file_index := 0
		for ch in rank_text {
			if ch >= '1' && ch <= '8' {
				file_index += int(ch - '0')
			} else if strings.contains_rune("pnbrqkPNBRQK", ch) {
				if file_index >= 8 {
					return board, 0, false, "board", "rank is too long"
				}
				board[rank_index][file_index] = ch
				file_index += 1
			} else {
				return board, 0, false, "board", "unexpected character"
			}
		}
		if file_index != 8 {
			return board, 0, false, "board", "rank does not have 8 squares"
		}
	}

	if len(fields[1]) != 1 {
		return board, 0, false, "side", "expected w or b"
	}
	side = rune(fields[1][0])
	if side != 'w' && side != 'b' {
		return board, 0, false, "side", "expected w or b"
	}

	if fields[2] != "-" {
		mask: u8
		for c in fields[2] {
			bit: u8
			if c == 'K' {
				bit = 1
			} else if c == 'Q' {
				bit = 2
			} else if c == 'k' {
				bit = 4
			} else if c == 'q' {
				bit = 8
			} else {
				return board, 0, false, "castling", "unexpected character"
			}
			if (mask & bit) != 0 {
				return board, 0, false, "castling", "duplicate right"
			}
			mask |= bit
		}
	}

	if fields[3] != "-" {
		if len(fields[3]) != 2 {
			return board, 0, false, "en passant", "expected square or -"
		}
		file := rune(fields[3][0])
		rank := rune(fields[3][1])
		if file < 'a' || file > 'h' || (rank != '3' && rank != '6') {
			return board, 0, false, "en passant", "invalid square"
		}
	}

	_, half_ok := parse_uint(fields[4])
	if !half_ok {
		return board, 0, false, "halfmove", "expected non-negative integer"
	}
	fullmove, full_ok := parse_uint(fields[5])
	if !full_ok || fullmove < 1 {
		return board, 0, false, "fullmove", "expected positive integer"
	}

	return board, side, true, "", ""
}

render :: proc(board: [8][8]rune, side: rune, sb: ^strings.Builder) {
	files := [8]string{"a", "b", "c", "d", "e", "f", "g", "h"}
	ranks := [8]string{"8", "7", "6", "5", "4", "3", "2", "1"}
	offset := 50
	square := 90

	fmt.sbprintf(sb, "<svg xmlns='http://www.w3.org/2000/svg' width='800' height='800' viewBox='0 0 800 800'>\n")
	fmt.sbprintf(sb, "<rect width='800' height='800' fill='#ffffff'/>\n")
	if side == 'w' {
		fmt.sbprintf(sb, "<text x='400' y='28' font-family='DejaVu Sans, Arial, sans-serif' font-size='20' text-anchor='middle' fill='#222222'>White to move</text>\n")
	} else {
		fmt.sbprintf(sb, "<text x='400' y='28' font-family='DejaVu Sans, Arial, sans-serif' font-size='20' text-anchor='middle' fill='#222222'>Black to move</text>\n")
	}

	for rank in 0 ..< 8 {
		for file in 0 ..< 8 {
			x := offset + file * square
			y := offset + rank * square
			color := "#f0d9b5"
			if (file + rank) % 2 != 0 {
				color = "#b58863"
			}
			fmt.sbprintf(sb, "<rect x='%d' y='%d' width='%d' height='%d' fill='%s'/>\n", x, y, square, square, color)
		}
	}

	for rank in 0 ..< 8 {
		for file in 0 ..< 8 {
			p := board[rank][file]
			if p == 0 {
				continue
			}
			fill := "#111111"
			stroke := "#ffffff"
			if p >= 'A' && p <= 'Z' {
				fill = "#ffffff"
				stroke = "#111111"
			}
			x := offset + file * square + square / 2
			y := offset + rank * square + square / 2
			fmt.sbprintf(sb, "<text x='%d' y='%d' font-family='DejaVu Sans, Segoe UI Symbol, Arial, sans-serif' font-size='64' text-anchor='middle' dominant-baseline='central' fill='%s' stroke='%s' stroke-width='1'>%s</text>\n", x, y, fill, stroke, piece_glyph(p))
		}
	}

	for file in 0 ..< 8 {
		x := offset + file * square + square / 2
		fmt.sbprintf(sb, "<text x='%d' y='790' font-family='DejaVu Sans, Arial, sans-serif' font-size='18' text-anchor='middle' fill='#222222'>%s</text>\n", x, files[file])
	}
	for rank in 0 ..< 8 {
		y := offset + rank * square + square / 2 + 6
		fmt.sbprintf(sb, "<text x='25' y='%d' font-family='DejaVu Sans, Arial, sans-serif' font-size='18' text-anchor='middle' fill='#222222'>%s</text>\n", y, ranks[rank])
	}

	fmt.sbprintf(sb, "</svg>\n")
}

main :: proc() {
	args := os.args
	fen := ""

	if len(args) >= 2 && args[1] == "--file" {
		if len(args) < 3 {
			fmt.eprintln("usage: odin run . -- \"<fen>\" or --file <path>")
			os.exit(1)
		}
		data, read_err := os.read_entire_file_from_path(args[2], context.allocator)
		if read_err != nil {
			fmt.eprintf("error: cannot read %s\n", args[2])
			os.exit(1)
		}
		defer delete(data)
		fen = strings.trim_space(string(data))
	} else if len(args) >= 2 {
		fen = args[1]
	} else {
		fmt.eprintln("usage: odin run . -- \"<fen>\" or --file <path>")
		os.exit(1)
	}

	board, side, ok, field, reason := parse_fen(fen)
	if !ok {
		fmt.eprintf("field %s: %s\n", field, reason)
		os.exit(1)
	}

	sb: strings.Builder
	strings.builder_init(&sb)
	defer strings.builder_destroy(&sb)
	render(board, side, &sb)
	svg := strings.to_string(sb)

	file, create_err := os.create("board.svg")
	if create_err != nil {
		fmt.eprintln("error: cannot create board.svg")
		os.exit(1)
	}
	defer os.close(file)

	_, write_err := os.write_string(file, svg)
	if write_err != nil {
		fmt.eprintln("error: cannot write board.svg")
		os.exit(1)
	}

	fmt.println("wrote: board.svg")
}
