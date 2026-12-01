function csv_escape(value::AbstractString)
    if occursin(',', value) || occursin('"', value) || occursin('\n', value) || occursin('\r', value)
        return "\"" * replace(value, "\"" => "\"\"") * "\""
    end
    return value
end

function parse_tap(path)
    lines = map(String, split(read(path, String), '\n'))
    if !isempty(lines) && startswith(lines[1], "\ufeff")
        lines[1] = replace(lines[1], "\ufeff" => "", count = 1)
    end

    plan = nothing
    tests = []
    errors = String[]
    seen = Set{Int}()
    next_number = 1

    for raw in lines
        line = rstrip(raw, '\r')
        if isempty(strip(line))
            continue
        end
        stripped = strip(line)
        if startswith(stripped, "TAP version")
            continue
        end
        plan_match = match(r"^1\.\.(\d+)\s*(?:#.*)?$", stripped)
        if plan_match !== nothing
            plan = parse(Int, plan_match.captures[1])
            continue
        end
        test_match = match(r"^(not ok|ok)\b(.*)$", line)
        if test_match === nothing
            continue
        end

        passed = test_match.captures[1] == "ok"
        rest = test_match.captures[2]

        number = nothing
        number_match = match(r"^\s+(\d+)\b(.*)$", rest)
        if number_match !== nothing
            number = parse(Int, number_match.captures[1])
            rest = number_match.captures[2]
        end

        directive = ""
        reason = ""
        description = rest
        if occursin(r"\s#\s*", rest)
            pieces = split(rest, r"\s#\s*"; limit = 2)
            description = pieces[1]
            tail = strip(String(pieces[2]))
            directive_parts = split(tail; limit = 2)
            if !isempty(directive_parts)
                directive = uppercase(String(directive_parts[1]))
                reason = length(directive_parts) > 1 ? String(directive_parts[2]) : ""
            end
        end

        title = ""
        title_match = match(r"^\s*-\s?(.*)$", description)
        if title_match !== nothing
            title = strip(String(title_match.captures[1]))
        else
            title = strip(String(description))
        end

        if !isempty(directive) && directive != "SKIP" && directive != "TODO"
            push!(errors, "unknown directive on line: " * String(stripped))
        end

        if number === nothing
            number = next_number
        end
        next_number = number + 1

        if number in seen
            push!(errors, "duplicate test number " * string(number))
        end
        push!(seen, number)

        push!(tests, (number = number, title = title, result = passed ? "ok" : "not ok", directive = directive))
    end

    if plan === nothing
        push!(errors, "missing plan line 1..N")
    elseif length(tests) != plan
        push!(errors, "plan says " * string(plan) * " tests, found " * string(length(tests)))
    end

    numbers = sort([test.number for test in tests])
    if numbers != collect(1:length(tests))
        push!(errors, "test numbers are not 1.." * string(length(tests)))
    end

    return tests, plan, errors
end

function write_csv(path, tests)
    open(path, "w") do io
        println(io, "number,title,result,directive")
        for test in tests
            println(io, join([
                string(test.number),
                csv_escape(test.title),
                csv_escape(test.result),
                csv_escape(test.directive),
            ], ","))
        end
    end
end

function main()
    if length(ARGS) < 1
        println(stderr, "usage: julia tap2csv.jl <tests.tap> [results.csv]")
        exit(2)
    end

    input = ARGS[1]
    output = length(ARGS) >= 2 ? ARGS[2] : "results.csv"

    if !isfile(input)
        println(stderr, "error: file not found: ", input)
        exit(2)
    end

    tests, plan, errors = parse_tap(input)
    ordered = sort(tests, by = test -> test.number)

    passed = count(test -> test.result == "ok" && test.directive == "", ordered)
    skipped = count(test -> test.directive == "SKIP", ordered)
    todo = count(test -> test.directive == "TODO", ordered)
    failed = count(test -> test.result != "ok" && test.directive != "SKIP" && test.directive != "TODO", ordered)

    try
        write_csv(output, ordered)
    catch err
        println(stderr, "error: cannot write ", output, ": ", err)
        exit(2)
    end

    println("total: ", length(ordered))
    println("passed: ", passed)
    println("failed: ", failed)
    println("skipped: ", skipped)
    println("todo: ", todo)
    if plan !== nothing
        println("plan: ", plan)
    end
    println("wrote: ", output)

    for message in errors
        println(stderr, "error: ", message)
    end

    exit(failed > 0 || !isempty(errors) ? 1 : 0)
end

main()
