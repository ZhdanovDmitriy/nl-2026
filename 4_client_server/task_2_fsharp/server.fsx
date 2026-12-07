open System
open System.Collections.Generic
open System.IO
open System.Net
open System.Text

let port = if fsi.CommandLineArgs.Length > 1 then int fsi.CommandLineArgs.[1] else 5002

let logLine (text: string) =
    let line = sprintf "%s  %s" (DateTime.Now.ToString("HH:mm:ss")) text
    Console.WriteLine line
    File.AppendAllText("server.log", line + "\n")

let fraction (a: int64) (b: int64) : string =
    if b = 0L then failwith "division by zero"
    let negative = (a < 0L) <> (b < 0L)
    let a = abs a
    let b = abs b
    let whole = a / b
    let mutable rest = a % b
    let sign = if negative then "-" else ""
    if rest = 0L then
        sprintf "%s%d" sign whole
    else
        let seen = Dictionary<int64, int>()
        let digits = StringBuilder()
        while rest <> 0L && not (seen.ContainsKey rest) do
            seen.[rest] <- digits.Length
            rest <- rest * 10L
            digits.Append(char (int (rest / b) + int '0')) |> ignore
            rest <- rest % b
        let ds = digits.ToString()
        if rest = 0L then
            sprintf "%s%d.%s" sign whole ds
        else
            let start = seen.[rest]
            sprintf "%s%d.%s(%s)" sign whole (ds.Substring(0, start)) (ds.Substring(start))

let htmlPage =
    """<!doctype html>
<html><head><meta charset="utf-8"><title>fraction</title></head>
<body>
<h1>Десятичная запись дроби</h1>
<form action="/frac" method="get">
  a = <input name="a" value="1">
  b = <input name="b" value="3">
  <button>Показать</button>
</form>
<p>Пример: <a href="/frac?a=1&b=6">1/6 = 0.1(6)</a></p>
</body></html>"""

let reply (ctx: HttpListenerContext) (status: int) (contentType: string) (body: string) =
    ctx.Response.StatusCode <- status
    ctx.Response.ContentType <- contentType
    let bytes = Encoding.UTF8.GetBytes body
    ctx.Response.ContentLength64 <- int64 bytes.Length
    ctx.Response.OutputStream.Write(bytes, 0, bytes.Length)
    ctx.Response.Close()

let handle (ctx: HttpListenerContext) =
    let path = ctx.Request.Url.AbsolutePath
    logLine (sprintf "%s %s" ctx.Request.HttpMethod path)
    match path with
    | "/" ->
        reply ctx 200 "text/html; charset=utf-8" htmlPage
    | "/frac" ->
        let aText = ctx.Request.QueryString.["a"]
        let bText = ctx.Request.QueryString.["b"]
        if isNull aText || isNull bText then
            reply ctx 400 "text/plain; charset=utf-8" "error: a and b are required\n"
        else
            match Int64.TryParse aText, Int64.TryParse bText with
            | (true, a), (true, b) when b <> 0L ->
                let text = fraction a b
                logLine (sprintf "  %d/%d = %s" a b text)
                reply ctx 200 "text/plain; charset=utf-8" (text + "\n")
            | (true, _), (true, 0L) ->
                reply ctx 400 "text/plain; charset=utf-8" "error: division by zero\n"
            | _ ->
                reply ctx 400 "text/plain; charset=utf-8" "error: a and b must be integers\n"
    | _ ->
        reply ctx 404 "text/plain; charset=utf-8" "error: not found\n"

let listener = new HttpListener()
listener.Prefixes.Add(sprintf "http://localhost:%d/" port)
try
    listener.Start()
with
| :? HttpListenerException as e ->
    printfn "error: cannot start listener on port %d: %s" port e.Message
    exit 1

printfn "listening on http://localhost:%d/" port
logLine (sprintf "started on port %d" port)

while true do
    let ctx = listener.GetContext()
    try
        handle ctx
    with
    | :? HttpListenerException -> ()
    | exn -> logLine ("error: " + exn.Message)
