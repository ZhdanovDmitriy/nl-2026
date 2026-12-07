@echo off
rem Toolchains for this repository, for one cmd window.
rem Run from the repository root:  env.cmd
rem (cmd only; in PowerShell the equivalent is: $env:PATH = '...;' + $env:PATH)
set "PATH=C:\msys64\mingw64\bin;C:\msys64\opt\ghc\ghc-9.10.3-x86_64-unknown-mingw32\bin;C:\msys64\opt\scala-cli;C:\msys64\opt\zig\zig-x86_64-windows-0.15.1;C:\msys64\opt\odin\dist;C:\msys64\opt\julia\julia-1.12.2\bin;C:\Strawberry\perl\bin;C:\msys64\opt\rust\cargo\bin;C:\msys64\opt\gnat\gnat-x86_64-windows64-15.3.0-1\bin;C:\msys64\opt\kotlinc\bin;C:\msys64\opt\dmd2\windows\bin;C:\msys64\opt\erlang\bin;C:\msys64\opt\elixir\bin;%PATH%"
rem The repository is on the Desktop, and the Desktop ACL forbids deleting child
rem files. Zig updates its cache by replacing files, so the cache is moved to TEMP.
set "ZIG_LOCAL_CACHE_DIR=%TEMP%\zig-cache"
rem Rust and Clojure live outside the default locations.
set "RUSTUP_HOME=C:\msys64\opt\rust\rustup"
set "CARGO_HOME=C:\msys64\opt\rust\cargo"
set "CLOJURE_CP=C:\msys64\opt\clojure\clojure-1.12.0.jar;C:\msys64\opt\clojure\spec.alpha-0.5.238.jar;C:\msys64\opt\clojure\core.specs.alpha-0.4.74.jar"
echo PATH updated: runghc, scala-cli, zig, odin, julia, rust, gnat, kotlinc, dmd, erl, elixir, nim, csi, swipl, perl, ruby, lua, sbcl.
