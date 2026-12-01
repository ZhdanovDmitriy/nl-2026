import scala.collection.mutable

def naive(n: Int, k: Int, calls: Array[Long]): BigInt =
  calls(0) += 1
  if k < 0 || k > n then BigInt(0)
  else if k == 0 || k == n then BigInt(1)
  else naive(n - 1, k - 1, calls) + naive(n - 1, k, calls)

def memoized(n: Int, k: Int, cache: mutable.Map[(Int, Int), BigInt], calls: Array[Long]): BigInt =
  calls(0) += 1
  if k < 0 || k > n then BigInt(0)
  else if k == 0 || k == n then BigInt(1)
  else cache.getOrElseUpdate((n, k), memoized(n - 1, k - 1, cache, calls) + memoized(n - 1, k, cache, calls))

def iterative(n: Int, k: Int): BigInt =
  var result = BigInt(1)
  var i = 0
  while i < k do
    result = result * (n - i) / (i + 1)
    i += 1
  result

@main def binomial(n: Int, k: Int): Unit =
  if n < 0 || k < 0 || k > n || n > 25 then
    println("usage: n k with 0 <= k <= n <= 25")
    sys.exit(1)
  def millis(start: Long, stop: Long): String =
    f"${(stop - start) / 1e6}%.3f"
  val naiveCalls = Array(0L)
  val t0 = System.nanoTime()
  val a = naive(n, k, naiveCalls)
  val t1 = System.nanoTime()
  val cache = mutable.Map.empty[(Int, Int), BigInt]
  val memoCalls = Array(0L)
  val b = memoized(n, k, cache, memoCalls)
  val t2 = System.nanoTime()
  val c = iterative(n, k)
  val t3 = System.nanoTime()
  println(s"n = $n, k = $k")
  println(s"naive     = $a  calls = ${naiveCalls(0)}  time = ${millis(t0, t1)} ms")
  println(s"memoized  = $b  calls = ${memoCalls(0)}  time = ${millis(t1, t2)} ms")
  println(s"iterative = $c  time = ${millis(t2, t3)} ms")
  println("match: " + (if a == b && b == c then "ok" else "FAIL"))
