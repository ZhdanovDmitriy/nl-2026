(require '[clojure.string :as str])

(defn parse-int [s]
  (Long/parseLong s))

(defn read-grid [path]
  (let [lines (->> (str/split-lines (slurp path))
                   (map str/trim)
                   (remove str/blank?))
        [header & rows] lines
        [h w] (mapv parse-int (str/split (str/trim header) #"\s+"))
        rows (mapv (fn [line] (mapv parse-int (str/split (str/trim line) #"\s+"))) rows)]
    (when (not= (count rows) h)
      (throw (ex-info (str "в файле " (count rows) " строк вместо " h) {})))
    (doseq [row rows]
      (when (not= (count row) w)
        (throw (ex-info (str "строка длиной " (count row) " вместо " w) {}))))
    {:h h :w w :rows rows}))

(defn edge-key [a b]
  (if (< a b) [a b] [b a]))

(defn add-edge [acc a b]
  (if (= a b)
    acc
    (update acc (edge-key a b) (fnil inc 0))))

(defn count-row [acc row]
  (reduce (fn [acc [a b]] (add-edge acc a b)) acc (partition 2 1 row)))

(defn count-row-boundary [acc top bottom]
  (reduce (fn [acc [a b]] (add-edge acc a b)) acc (map vector top bottom)))

(defn band-edges [rows start end]
  (let [vertical (reduce count-row {} (subvec rows start end))
        horizontal (reduce (fn [acc r] (count-row-boundary acc (nth rows r) (nth rows (inc r))))
                           {}
                           (range start (dec end)))]
    (merge-with + vertical horizontal)))

(defn band-with-boundary [rows start end h]
  (let [base (band-edges rows start end)
        boundary (if (< end h)
                   (count-row-boundary {} (nth rows (dec end)) (nth rows end))
                   {})]
    (merge-with + base boundary)))

(defn sequential-edges [rows]
  (let [vertical (reduce count-row {} rows)
        horizontal (reduce (fn [acc r] (count-row-boundary acc (nth rows r) (nth rows (inc r))))
                           {}
                           (range 0 (dec (count rows))))]
    (merge-with + vertical horizontal)))

(defn split-bands [h p]
  (let [p (min p h)
        base (quot h p)
        extra (rem h p)]
    (loop [i 0 start 0 acc []]
      (if (= i p)
        acc
        (let [len (+ base (if (< i extra) 1 0))]
          (recur (inc i) (+ start len) (conj acc [start (+ start len)])))))))

(defn sum-values [m]
  (reduce + 0 (vals m)))

(defn -main [& args]
  (when (< (count args) 1)
    (println "usage: grid.clj <grid.txt> [threads]")
    (System/exit 2))
  (let [path (first args)
        threads (if (>= (count args) 2) (parse-int (second args)) 4)
        {:keys [h w rows]} (read-grid path)
        bands (split-bands h threads)
        futures (mapv (fn [[start end]] (future (band-with-boundary rows start end h))) bands)
        parts (mapv deref futures)
        merged (apply merge-with + parts)
        total (sum-values merged)
        sequential (sequential-edges rows)
        same (= (into (sorted-map) merged) (into (sorted-map) sequential))]

    (println (str "grid: " h "x" w ", threads: " threads ", bands: " (count bands)))
    (println (str "total length: " total))
    (println "by pair:")
    (doseq [[[a b] len] (sort-by key merged)]
      (println (str "  " a "-" b ": " len)))
    (println "per band:")
    (doseq [[[start end] part] (map vector bands parts)]
      (println (str "  band rows " start "-" (dec end) ": " (sum-values part))))
    (println (str "check: parallel = sequential -> " (if same "ok" "FAIL")))
    (when-not same
      (System/exit 1))))

(apply -main *command-line-args*)
