import java.io.BufferedReader
import java.io.BufferedWriter
import java.io.File
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.ServerSocket
import java.net.Socket
import kotlin.concurrent.thread
import kotlin.math.abs

data class Point(val x: Double, val y: Double)

fun readPolygon(path: String): List<Point> {
    val tokens = File(path).readText().trim().split(Regex("\\s+")).filter { it.isNotEmpty() }
    if (tokens.isEmpty()) error("empty polygon file")
    val n = tokens[0].toIntOrNull() ?: error("first line must be the number of vertices")
    if (tokens.size < 1 + 2 * n) error("expected $n points, found ${(tokens.size - 1) / 2}")
    return (0 until n).map { i ->
        val x = tokens[1 + 2 * i].toDoubleOrNull() ?: error("bad x in point ${i + 1}")
        val y = tokens[2 + 2 * i].toDoubleOrNull() ?: error("bad y in point ${i + 1}")
        Point(x, y)
    }
}

const val EPS = 1e-9

fun onSegment(p: Point, a: Point, b: Point): Boolean {
    val cross = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
    if (abs(cross) > EPS) return false
    return p.x >= minOf(a.x, b.x) - EPS && p.x <= maxOf(a.x, b.x) + EPS &&
        p.y >= minOf(a.y, b.y) - EPS && p.y <= maxOf(a.y, b.y) + EPS
}

fun classify(polygon: List<Point>, p: Point): String {
    for (i in polygon.indices) {
        val a = polygon[i]
        val b = polygon[(i + 1) % polygon.size]
        if (onSegment(p, a, b)) return "BOUNDARY"
    }

    var inside = false
    for (i in polygon.indices) {
        val a = polygon[i]
        val b = polygon[(i + 1) % polygon.size]
        val crossesY = (a.y > p.y) != (b.y > p.y)
        if (crossesY) {
            val xCross = (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x
            if (p.x < xCross) inside = !inside
        }
    }
    return if (inside) "INSIDE" else "OUTSIDE"
}

class Log {
    @Synchronized
    fun put(line: String) {
        val text = "${java.time.LocalTime.now().toString().take(8)}  $line"
        println(text)
        File("server.log").appendText(text + "\n")
    }
}

fun serveClient(socket: Socket, polygon: List<Point>, log: Log) {
    val name = "${socket.inetAddress.hostAddress}:${socket.port}"
    log.put("connect $name")
    socket.use {
        val reader = BufferedReader(InputStreamReader(it.getInputStream(), Charsets.UTF_8))
        val writer = BufferedWriter(OutputStreamWriter(it.getOutputStream(), Charsets.UTF_8))
        while (true) {
            val line = reader.readLine() ?: break
            val trimmed = line.trim()
            if (trimmed.isEmpty()) continue
            if (trimmed.equals("QUIT", ignoreCase = true)) {
                log.put("quit $name")
                break
            }
            val parts = trimmed.split(Regex("\\s+"))
            if (parts.size != 2) {
                writer.write("ERROR expected x y\r\n")
                writer.flush()
                log.put("bad request $name: $trimmed")
                continue
            }
            val x = parts[0].toDoubleOrNull()
            val y = parts[1].toDoubleOrNull()
            if (x == null || y == null) {
                writer.write("ERROR expected numbers\r\n")
                writer.flush()
                log.put("bad numbers $name: $trimmed")
                continue
            }
            val answer = classify(polygon, Point(x, y))
            writer.write("$answer\r\n")
            writer.flush()
            log.put("query $name: $x $y -> $answer")
        }
    }
    log.put("disconnect $name")
}

fun main(args: Array<String>) {
    if (args.size != 2) {
        println("usage: server.jar <polygon.txt> <port>")
        return
    }
    val polygon = readPolygon(args[0])
    val port = args[1].toIntOrNull()
    if (port == null || port !in 1..65535) {
        println("error: bad port")
        return
    }
    val log = Log()
    ServerSocket(port).use { server ->
        println("polygon: ${polygon.size} vertices, listening on port $port")
        while (true) {
            val socket = server.accept()
            thread(isDaemon = true) { serveClient(socket, polygon, log) }
        }
    }
}
