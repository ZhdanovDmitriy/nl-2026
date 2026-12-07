use std::env;
use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::sync::{mpsc, Arc, Mutex};
use std::thread;

struct Image {
    width: usize,
    height: usize,
    data: Vec<u8>,
}
struct Stats {
    done: usize,
    errors: usize,
    per_worker: Vec<usize>,
    report: Vec<String>,
}


fn skip_space(bytes: &[u8], pos: &mut usize) {
    while *pos < bytes.len() {
        match bytes[*pos] {
            b'#' => {
                while *pos < bytes.len() && bytes[*pos] != b'\n' {
                    *pos += 1;
                }
            }
            b if b.is_ascii_whitespace() => *pos += 1,
            _ => break,
        }
    }
}
fn next_token<'a>(bytes: &'a [u8], pos: &mut usize) -> Option<&'a [u8]> {
    skip_space(bytes, pos);
    let start = *pos;
    while *pos < bytes.len() && !bytes[*pos].is_ascii_whitespace() && bytes[*pos] != b'#' {
        *pos += 1;
    }
    if *pos == start {
        None
    } else {
        Some(&bytes[start..*pos])
    }
}


fn parse_ppm(bytes: &[u8]) -> Result<Image, String> {
    let mut pos = 0usize;
    let magic = next_token(bytes, &mut pos).ok_or("пустой файл")?;
    if magic != b"P6" {
        return Err("ожидается P6".to_string());
    }
    let width = number(next_token(bytes, &mut pos))?;
    let height = number(next_token(bytes, &mut pos))?;
    let maxval = number(next_token(bytes, &mut pos))?;
    if maxval != 255 {
        return Err(format!("ожидается 8 бит на канал, а не {}", maxval));
    }
    if width == 0 || height == 0 {
        return Err("нулевой размер".to_string());
    }
    if pos >= bytes.len() {
        return Err("нет данных после заголовка".to_string());
    }
    if bytes[pos] == b'\r' && pos + 1 < bytes.len() && bytes[pos + 1] == b'\n' {
        pos += 2;
    } else {
        pos += 1;
    }
    let need = width * height * 3;
    if bytes.len() < pos + need {
        return Err("данных меньше, чем указано в заголовке".to_string());
    }
    Ok(Image {
        width,
        height,
        data: bytes[pos..pos + need].to_vec(),
    })
}
fn number(token: Option<&[u8]>) -> Result<usize, String> {
    let token = token.ok_or("неожиданный конец заголовка")?;
    let text = std::str::from_utf8(token).map_err(|_| "заголовок не в ASCII")?;
    text.parse::<usize>()
        .map_err(|_| format!("плохое число: {}", text))
}


fn write_ppm(path: &Path, img: &Image) -> io::Result<()> {
    let mut out = Vec::with_capacity(img.data.len() + 32);
    out.extend_from_slice(format!("P6\n{} {}\n255\n", img.width, img.height).as_bytes());
    out.extend_from_slice(&img.data);
    fs::write(path, out)
}

fn blend(img: &mut Image, x: usize, y: usize, rgb: [u8; 3], alpha: f32) {
    if x >= img.width || y >= img.height {
        return;
    }
    let idx = (y * img.width + x) * 3;
    for c in 0..3 {
        let dst = img.data[idx + c] as f32;
        let src = rgb[c] as f32;
        img.data[idx + c] = (src * alpha + dst * (1.0 - alpha)).round() as u8;
    }
}
fn fill_rect(img: &mut Image, x0: usize, y0: usize, w: usize, h: usize, rgb: [u8; 3], alpha: f32) {
    for y in y0..y0 + h {
        for x in x0..x0 + w {
            blend(img, x, y, rgb, alpha);
        }
    }
}



fn glyph(c: char) -> [u8; 5] {
    match c {
        ' ' => [0x00, 0x00, 0x00, 0x00, 0x00],
        '?' => [0x7F, 0x41, 0x5D, 0x41, 0x7F],
        '0' => [0x3E, 0x51, 0x49, 0x45, 0x3E],
        '1' => [0x00, 0x42, 0x7F, 0x40, 0x00],
        '2' => [0x42, 0x61, 0x51, 0x49, 0x46],
        '3' => [0x21, 0x41, 0x45, 0x4B, 0x31],
        '4' => [0x18, 0x14, 0x12, 0x7F, 0x10],
        '5' => [0x27, 0x45, 0x45, 0x45, 0x39],
        '6' => [0x3C, 0x4A, 0x49, 0x49, 0x30],
        '7' => [0x01, 0x71, 0x09, 0x05, 0x03],
        '8' => [0x36, 0x49, 0x49, 0x49, 0x36],
        '9' => [0x06, 0x49, 0x49, 0x29, 0x1E],
        'A' => [0x7E, 0x11, 0x11, 0x11, 0x7E],
        'B' => [0x7F, 0x49, 0x49, 0x49, 0x36],
        'C' => [0x3E, 0x41, 0x41, 0x41, 0x22],
        'D' => [0x7F, 0x41, 0x41, 0x22, 0x1C],
        'E' => [0x7F, 0x49, 0x49, 0x49, 0x41],
        'F' => [0x7F, 0x09, 0x09, 0x09, 0x01],
        'G' => [0x3E, 0x41, 0x49, 0x49, 0x7A],
        'H' => [0x7F, 0x08, 0x08, 0x08, 0x7F],
        'I' => [0x00, 0x41, 0x7F, 0x41, 0x00],
        'J' => [0x20, 0x40, 0x41, 0x3F, 0x01],
        'K' => [0x7F, 0x08, 0x14, 0x22, 0x41],
        'L' => [0x7F, 0x40, 0x40, 0x40, 0x40],
        'M' => [0x7F, 0x02, 0x0C, 0x02, 0x7F],
        'N' => [0x7F, 0x04, 0x08, 0x10, 0x7F],
        'O' => [0x3E, 0x41, 0x41, 0x41, 0x3E],
        'P' => [0x7F, 0x09, 0x09, 0x09, 0x06],
        'Q' => [0x3E, 0x41, 0x51, 0x21, 0x5E],
        'R' => [0x7F, 0x09, 0x19, 0x29, 0x46],
        'S' => [0x46, 0x49, 0x49, 0x49, 0x31],
        'T' => [0x01, 0x01, 0x7F, 0x01, 0x01],
        'U' => [0x3F, 0x40, 0x40, 0x40, 0x3F],
        'V' => [0x1F, 0x20, 0x40, 0x20, 0x1F],
        'W' => [0x3F, 0x40, 0x38, 0x40, 0x3F],
        'X' => [0x63, 0x14, 0x08, 0x14, 0x63],
        'Y' => [0x07, 0x08, 0x70, 0x08, 0x07],
        'Z' => [0x61, 0x51, 0x49, 0x45, 0x43],
        _ => [0x7F, 0x41, 0x5D, 0x41, 0x7F],
    }
}
fn draw_text(img: &mut Image, x0: usize, y0: usize, text: &str, scale: usize, rgb: [u8; 3], alpha: f32) {
    let mut cursor = x0;
    for ch in text.chars() {
        let rows = glyph(ch);
        for (col, bits) in rows.iter().enumerate() {
            for row in 0..7 {
                if bits & (1 << row) == 0 {
                    continue;
                }
                for dy in 0..scale {
                    for dx in 0..scale {
                        blend(img, cursor + col * scale + dx, y0 + row * scale + dy, rgb, alpha);
                    }
                }
            }
        }
        cursor += 6 * scale;
    }
}


fn watermark(img: &mut Image, text: &str) {
    let text: String = text.to_ascii_uppercase();
    let scale = 2usize;
    let text_w = text.chars().count() * 6 * scale;
    let text_h = 7 * scale;
    let pad = 6usize;
    let box_w = text_w + pad * 2;
    let box_h = text_h + pad * 2;
    if img.width < box_w + 8 || img.height < box_h + 8 {
        return watermark_scaled(img, &text, 1);
    }
    let x0 = img.width - box_w - 8;
    let y0 = img.height - box_h - 8;
    fill_rect(img, x0, y0, box_w, box_h, [0, 0, 0], 0.45);
    draw_text(img, x0 + pad, y0 + pad, &text, scale, [255, 255, 255], 0.85);
}
fn watermark_scaled(img: &mut Image, text: &str, scale: usize) {
    let pad = 4usize;
    let box_w = text.chars().count() * 6 * scale + pad * 2;
    let box_h = 7 * scale + pad * 2;
    if img.width < box_w || img.height < box_h {
        return;
    }
    let x0 = img.width - box_w;
    let y0 = img.height - box_h;
    fill_rect(img, x0, y0, box_w, box_h, [0, 0, 0], 0.45);
    draw_text(img, x0 + pad, y0 + pad, text, scale, [255, 255, 255], 0.85);
}


fn process(path: &Path, out_dir: &Path, text: &str) -> Result<(), String> {
    let bytes = fs::read(path).map_err(|e| e.to_string())?;
    let mut img = parse_ppm(&bytes)?;
    watermark(&mut img, text);
    let name = path
        .file_name()
        .ok_or("нет имени файла")?
        .to_string_lossy()
        .to_string();
    let out_path = out_dir.join(name);
    write_ppm(&out_path, &img).map_err(|e| e.to_string())
}


fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.len() != 4 {
        eprintln!("usage: watermark <input_dir> <output_dir> <text> <workers>");
        std::process::exit(2);
    }
    let input_dir = PathBuf::from(&args[0]);
    let output_dir = PathBuf::from(&args[1]);
    let text = args[2].clone();
    let workers: usize = match args[3].parse() {
        Ok(v) if v >= 1 => v,
        _ => {
            eprintln!("error: workers must be a positive number");
            std::process::exit(2);
        }
    };

    if !input_dir.is_dir() {
        eprintln!("error: not a directory: {}", input_dir.display());
        std::process::exit(2);
    }
    if let Err(e) = fs::create_dir_all(&output_dir) {
        eprintln!("error: cannot create {}: {}", output_dir.display(), e);
        std::process::exit(2);
    }

    let mut files: Vec<PathBuf> = fs::read_dir(&input_dir)
        .expect("cannot read input dir")
        .filter_map(|e| e.ok())
        .map(|e| e.path())
        .filter(|p| {
            p.extension()
                .map(|e| e.to_string_lossy().to_ascii_lowercase() == "ppm")
                .unwrap_or(false)
        })
        .collect();
    files.sort();

    if files.is_empty() {
        eprintln!("error: no .ppm files in {}", input_dir.display());
        std::process::exit(2);
    }

    let (tx, rx) = mpsc::channel::<PathBuf>();
    let rx = Arc::new(Mutex::new(rx));
    let stats = Arc::new(Mutex::new(Stats {
        done: 0,
        errors: 0,
        per_worker: vec![0; workers],
        report: Vec::new(),
    }));

    let mut handles = Vec::new();
    for id in 0..workers {
        let rx = Arc::clone(&rx);
        let stats = Arc::clone(&stats);
        let out_dir = output_dir.clone();
        let text = text.clone();
        handles.push(thread::spawn(move || loop {
            let next = {
                let guard = rx.lock().unwrap();
                guard.recv()
            };
            let path = match next {
                Ok(p) => p,
                Err(_) => break,
            };
            let name = path
                .file_name()
                .map(|n| n.to_string_lossy().to_string())
                .unwrap_or_default();
            let mut s = stats.lock().unwrap();
            s.per_worker[id] += 1;
            let result = process(&path, &out_dir, &text);
            match result {
                Ok(()) => {
                    s.done += 1;
                    s.report.push(format!("OK  {}", name));
                }
                Err(e) => {
                    s.errors += 1;
                    s.report.push(format!("ERR {}: {}", name, e));
                }
            }
        }));
    }

    for file in files {
        if tx.send(file).is_err() {
            break;
        }
    }
    drop(tx);

    for handle in handles {
        let _ = handle.join();
    }

    let stats = stats.lock().unwrap();
    let mut report = String::new();
    report.push_str(&format!("input dir:  {}\n", input_dir.display()));
    report.push_str(&format!("output dir: {}\n", output_dir.display()));
    report.push_str(&format!(
        "files: {}, done: {}, errors: {}, workers: {}\n\n",
        stats.done + stats.errors,
        stats.done,
        stats.errors,
        workers
    ));
    for line in &stats.report {
        report.push_str(line);
        report.push('\n');
    }
    report.push_str("\nper worker:\n");
    for (i, count) in stats.per_worker.iter().enumerate() {
        report.push_str(&format!("  worker {}: {} files\n", i, count));
    }
    if let Err(e) = fs::write("report.txt", &report) {
        eprintln!("error: cannot write report.txt: {}", e);
    }

    println!("done: {}, errors: {}, workers: {}", stats.done, stats.errors, workers);
    for (i, count) in stats.per_worker.iter().enumerate() {
        println!("worker {}: {} files", i, count);
    }
    println!("report: report.txt");
}
