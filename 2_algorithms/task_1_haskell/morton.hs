module Main where

import Data.Bits ((.&.), (.|.), shiftL, shiftR)
import Data.List (sort)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import Text.Read (readMaybe)

morton :: Int -> Int -> Int -> Int
morton k x y
  | k <= 0 = 0
  | otherwise = quadrant * (4 ^ (k - 1)) + morton (k - 1) x' y'
  where
    half = 1 `shiftL` (k - 1)
    qx = if x >= half then 1 else 0
    qy = if y >= half then 1 else 0
    quadrant = qx + 2 * qy
    x' = x `mod` half
    y' = y `mod` half

bit :: Int -> Int -> Int -> Int
bit v i s = ((v `shiftR` i) .&. 1) `shiftL` s

interleave :: Int -> Int -> Int -> Int
interleave k x y = foldl step 0 [0 .. k - 1]
  where
    step acc i = acc .|. bit x i (2 * i) .|. bit y i (2 * i + 1)

main :: IO ()
main = do
  args <- getArgs
  let k = case args of
            (a : _) -> case readMaybe a of
                         Just v -> v
                         Nothing -> -1
            [] -> 3
  if k < 0 || k > 10
    then do
      putStrLn "usage: morton.hs <k> with 0 <= k <= 10"
      exitFailure
    else do
      let side = 1 `shiftL` k
          codes = [[morton k x y | x <- [0 .. side - 1]] | y <- [0 .. side - 1]]
          flat = concat codes
          sortedCodes = sort flat
          uniqueOk = and (zipWith (<) sortedCodes (drop 1 sortedCodes))
          rangeOk = sortedCodes == [0 .. side * side - 1]
          bitOk = and [morton k x y == interleave k x y | x <- [0 .. side - 1], y <- [0 .. side - 1]]
      mapM_ (putStrLn . unwords . map show) codes
      putStrLn ""
      putStrLn ("k = " ++ show k ++ ", side = " ++ show side)
      putStrLn ("unique: " ++ yes uniqueOk)
      putStrLn ("range: " ++ yes rangeOk)
      putStrLn ("bit code: " ++ yes bitOk)

yes :: Bool -> String
yes b = if b then "ok" else "FAIL"
