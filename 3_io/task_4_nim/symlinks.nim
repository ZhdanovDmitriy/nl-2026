import std/os

var dirCount = 0
var fileCount = 0
var linkCount = 0
var brokenCount = 0
var accessCount = 0
var report = ""

proc checkLink(path: string, isDirLink: bool) =
  inc linkCount
  var target = ""
  try:
    target = expandSymlink(path)
  except OSError as e:
    inc accessCount
    echo "access error: ", path, ": ", e.msg
    return
  let resolved =
    if target.isAbsolute:
      target
    else:
      parentDir(path) / target
  if fileExists(resolved) or dirExists(resolved):
    return
  inc brokenCount
  let kind = if isDirLink: "dir" else: "file"
  let line = path & " -> " & target & " [" & kind & "] BROKEN"
  echo line
  report.add(line & "\n")

proc scan(dir: string) =
  inc dirCount
  try:
    for kind, path in walkDir(dir, relative = false):
      case kind
      of pcDir:
        scan(path)
      of pcFile:
        inc fileCount
      of pcLinkToFile:
        checkLink(path, false)
      of pcLinkToDir:
        checkLink(path, true)
  except OSError as e:
    inc accessCount
    echo "access error: ", dir, ": ", e.msg

let args = commandLineParams()
if args.len < 1:
  echo "usage: symlinks <directory>"
  quit(2)

let root = args[0]
if not dirExists(root):
  echo "error: not a directory: ", root
  quit(2)

scan(root)
writeFile("broken_links.txt", report)

echo ""
echo "directories: ", dirCount
echo "files: ", fileCount
echo "links: ", linkCount
echo "broken links: ", brokenCount
echo "access errors: ", accessCount
