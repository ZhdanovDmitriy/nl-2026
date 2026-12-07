import std.stdio;
import std.socket;
import std.string;
import std.conv;
import std.array;
import std.algorithm;

immutable string[] NAMES =
    ["black", "brown", "red", "orange", "yellow", "green", "blue", "violet", "grey", "white"];

int digitOf(string name) {
    foreach (i, n; NAMES) {
        if (n == name) return cast(int) i;
    }
    return -1;
}

int multiplierOf(string name) {
    if (name == "gold") return -1;
    if (name == "silver") return -2;
    return digitOf(name);
}

int toleranceOf(string name) {
    switch (name) {
        case "gold": return 5;
        case "silver": return 10;
        case "none": return 20;
        default: return -1;
    }
}

string decode(string text) {
    string[] parts = text
        .toLower
        .replace(",", " ")
        .split
        .filter!(p => !p.empty)
        .array;

    if (parts.length != 4 && parts.length != 5) {
        return format("ERROR expected 4 or 5 colors, got %d", parts.length);
    }

    int[] digits;
    int multiplier;
    int tolerance;

    if (parts.length == 4) {
        int d1 = digitOf(parts[0]);
        int d2 = digitOf(parts[1]);
        multiplier = multiplierOf(parts[2]);
        tolerance = toleranceOf(parts[3]);
        if (d1 < 0) return "ERROR unknown color: " ~ parts[0];
        if (d2 < 0) return "ERROR unknown color: " ~ parts[1];
        if (multiplier < -2) return "ERROR unknown multiplier: " ~ parts[2];
        if (tolerance < 0) return "ERROR unknown tolerance: " ~ parts[3];
        digits = [d1, d2];
    } else {
        int d1 = digitOf(parts[0]);
        int d2 = digitOf(parts[1]);
        int d3 = digitOf(parts[2]);
        multiplier = multiplierOf(parts[3]);
        tolerance = toleranceOf(parts[4]);
        if (d1 < 0) return "ERROR unknown color: " ~ parts[0];
        if (d2 < 0) return "ERROR unknown color: " ~ parts[1];
        if (d3 < 0) return "ERROR unknown color: " ~ parts[2];
        if (multiplier < -2) return "ERROR unknown multiplier: " ~ parts[3];
        if (tolerance < 0) return "ERROR unknown tolerance: " ~ parts[4];
        digits = [d1, d2, d3];
    }

    double scale = 1.0;
    if (multiplier >= 0) {
        foreach (i; 0 .. multiplier) scale *= 10.0;
    } else {
        foreach (i; 0 .. -multiplier) scale /= 10.0;
    }

    double base = 0.0;
    foreach (d; digits) base = base * 10.0 + d;

    double value = base * scale;
    string valueText = (value == to!long(value))
        ? format("%d", to!long(value))
        : format("%g", value);

    return format("%s Ohm +/- %d%%", valueText, tolerance);
}

void main() {
    auto sock = new UdpSocket(AddressFamily.INET);
    sock.bind(new InternetAddress(5003));
    writeln("listening on udp 5003");

    ubyte[2048] buffer;
    while (true) {
        Address from;
        auto received = sock.receiveFrom(buffer[], from);
        if (received <= 0) continue;
        string text = cast(string) buffer[0 .. received];
        string reply = decode(text);
        sock.sendTo(reply, from);
        writeln("request: ", text, " -> ", reply);
    }
}
