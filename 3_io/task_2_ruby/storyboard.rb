require 'json'
require 'fileutils'

path = ARGV[0]
if path.nil?
  warn 'usage: ruby storyboard.rb <scenes.json>'
  exit 2
end

unless File.file?(path)
  warn "error: file not found: #{path}"
  exit 2
end

begin
  source = File.read(path, encoding: 'UTF-8').sub(/\A\uFEFF/, '')
  scenes = JSON.parse(source)
rescue JSON::ParserError => e
  warn "error: invalid JSON: #{e.message}"
  exit 2
end

unless scenes.is_a?(Array) && scenes.all? { |scene| scene.is_a?(Hash) }
  warn 'error: JSON root must be an array of scene objects'
  exit 2
end

def parse_index(value, count)
  return nil if value.nil?
  index = Integer(value, exception: false)
  return nil if index.nil? || index < 1 || index > count
  index - 1
end

def print_scenes(scenes)
  if scenes.empty?
    puts '(no scenes)'
    return
  end
  puts format('%3s  %-4s  %-28s  %7s  %s', '#', 'id', 'title', 'seconds', 'note')
  scenes.each_with_index do |scene, i|
    puts format('%3d  %-4s  %-28s  %7s  %s',
                i + 1,
                scene['id'].to_s,
                scene['title'].to_s,
                scene['seconds'].to_s,
                scene['note'].to_s)
  end
end

def next_id(scenes)
  ids = scenes.map { |scene| scene['id'] }.select { |id| id.is_a?(Integer) }
  ids.empty? ? 1 : ids.max + 1
end

def print_help
  puts 'commands:'
  puts '  list                 show scenes'
  puts '  up N                 move scene N one position up'
  puts '  down N               move scene N one position down'
  puts '  top N                move scene N to the top'
  puts '  bottom N             move scene N to the bottom'
  puts '  add TITLE            append a new scene'
  puts '  delete N             remove scene N'
  puts '  save                 write scenes to the JSON file'
  puts '  quit                 exit without saving'
  puts '  help                 show this text'
end

backed_up = false
modified = false

loop do
  print '> '
  line = STDIN.gets
  break if line.nil?
  parts = line.strip.split(/\s+/)
  next if parts.empty?
  command = parts.shift.downcase

  case command
  when 'list', 'l'
    print_scenes(scenes)
  when 'up', 'u'
    index = parse_index(parts[0], scenes.length)
    if index.nil?
      puts 'error: scene number is out of range'
    elsif index.zero?
      puts 'error: scene is already first'
    else
      scenes[index - 1], scenes[index] = scenes[index], scenes[index - 1]
      modified = true
      puts "moved scene #{index + 1} up"
    end
  when 'down', 'd'
    index = parse_index(parts[0], scenes.length)
    if index.nil?
      puts 'error: scene number is out of range'
    elsif index == scenes.length - 1
      puts 'error: scene is already last'
    else
      scenes[index + 1], scenes[index] = scenes[index], scenes[index + 1]
      modified = true
      puts "moved scene #{index + 1} down"
    end
  when 'top', 't'
    index = parse_index(parts[0], scenes.length)
    if index.nil?
      puts 'error: scene number is out of range'
    elsif index.zero?
      puts 'error: scene is already first'
    else
      scene = scenes.delete_at(index)
      scenes.unshift(scene)
      modified = true
      puts "moved scene #{index + 1} to the top"
    end
  when 'bottom', 'b'
    index = parse_index(parts[0], scenes.length)
    if index.nil?
      puts 'error: scene number is out of range'
    elsif index == scenes.length - 1
      puts 'error: scene is already last'
    else
      scene = scenes.delete_at(index)
      scenes.push(scene)
      modified = true
      puts "moved scene #{index + 1} to the bottom"
    end
  when 'add', 'a'
    title = parts.join(' ').strip
    if title.empty?
      puts 'error: title is required'
    else
      scenes << { 'id' => next_id(scenes), 'title' => title, 'seconds' => 0, 'note' => '' }
      modified = true
      puts "added scene #{scenes.length}"
    end
  when 'delete', 'del'
    index = parse_index(parts[0], scenes.length)
    if index.nil?
      puts 'error: scene number is out of range'
    else
      scene = scenes.delete_at(index)
      modified = true
      puts "deleted scene #{index + 1}: #{scene['title']}"
    end
  when 'save', 's'
    unless backed_up
      FileUtils.cp(path, "#{path}.bak")
      backed_up = true
      puts "backup written to #{path}.bak"
    end
    File.write(path, JSON.pretty_generate(scenes) + "\n", encoding: 'UTF-8')
    modified = false
    puts "saved #{scenes.length} scenes to #{path}"
  when 'quit', 'q', 'exit'
    puts 'warning: unsaved changes' if modified
    break
  when 'help', 'h', '?'
    print_help
  else
    puts "error: unknown command: #{command}"
  end
end
