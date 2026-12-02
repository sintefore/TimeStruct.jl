using TestItems
using TestItemRunner
using TimeStruct
using Aqua

@testitem "General TimePeriod" begin
    struct _DummyStruct <: TimeStructure{Int} end
    struct _DummyPeriod <: TimeStruct.TimePeriod end

    dummy = _DummyPeriod()

    @test TimeStruct._opscen(dummy) == 1
    @test TimeStruct._strat_per(dummy) == 1
    @test TimeStruct._branch(dummy) == 1
    @test_throws ErrorException TimeStruct._oper(dummy)
    @test_throws ErrorException duration(dummy)
    @test probability(dummy) == 1
    @test_throws ErrorException isfirst(dummy)
end

@testitem "SimpleTimes" begin
    day = SimpleTimes(24, 1)
    @test first(day) == TimeStruct.SimplePeriod(1, 1)
    @test length(day) == 24
    @test isfirst(TimeStruct.SimplePeriod(1, 1))
    @test first(day) < TimeStruct.SimplePeriod(3, 1)

    tops = collect(t for t in day)
    @test tops[2] == TimeStruct.SimplePeriod(2, 1)

    ts = SimpleTimes([4, 4, 4, 6, 3, 3])
    @test length(ts) == 6
    @test first(ts) == TimeStruct.SimplePeriod(1, 4)
    @test duration(first(ts)) == 4
    @test TimeStruct._total_duration(ts) == 24

    @test_throws ArgumentError SimpleTimes(15, [4, 4, 4, 6, 3, 3])
end

@testitem "SimpleTimes with units" begin
    using Unitful

    periods = SimpleTimes([24, 24, 48, 96], u"hr")
    @test duration(first(periods)) == 24u"hr"
    @test TimeStruct._total_duration(periods) == 192u"hr"
end

@testitem "CalendarTimes" begin
    using Dates
    using TimeZones

    year = CalendarTimes(DateTime(2024, 1, 1), 12, Month(1))
    @test length(year) == 12

    @test first(year) ==
          TimeStruct.CalendarPeriod(DateTime(2024, 1, 1), DateTime(2024, 2, 1), 1)
    @test TimeStruct._total_duration(year) == 366 * 24

    months = collect(year)
    @test duration(months[2]) == 29 * 24

    # 10 weeks with reduced length due to DST
    periods = CalendarTimes(DateTime(2023, 3, 1), tz"Europe/Berlin", 10, Week(1))
    dur = [duration(w) for w in periods]
    @test TimeStruct._total_duration(periods) == 10 * 168 - 1
    @test dur[4] == 167

    # 10 weeks not affected by DST
    periods = CalendarTimes(DateTime(2023, 4, 1), tz"Europe/Berlin", 10, Week(1))
    dur = [duration(w) for w in periods]
    @test TimeStruct._total_duration(periods) == 10 * 168
    @test dur[4] == 168

    hours = CalendarTimes(
        DateTime(2023, 3, 25),
        DateTime(2023, 3, 26),
        tz"Europe/Berlin",
        Hour(1),
    )
    @test TimeStruct._total_duration(hours) == 24

    hours = CalendarTimes(
        DateTime(2023, 3, 26),
        DateTime(2023, 3, 27),
        tz"Europe/Berlin",
        Hour(1),
    )
    @test TimeStruct._total_duration(hours) == 23

    days = CalendarTimes(Date(2023, 10, 1), Date(2023, 10, 27), Day(2))
    @test TimeStruct._total_duration(days) == 13 * 48
end

@testitem "OperationalScenarios" begin
    # 5 scenarios with 10 periods
    ts = OperationalScenarios(5, SimpleTimes(10, 1))
    @test length(ts) == length(collect(ts))
    @test TimeStruct._total_duration(ts) == 10

    # Iterating through operational scenarios
    scens = opscenarios(ts)
    @test length(scens) == 5
    scen_coll = collect(scens)
    @test length(scen_coll) == 5

    @test typeof(scen_coll[3]) == TimeStruct.OperationalScenario{Int,SimpleTimes{Int}}
    @test probability(scen_coll[3]) == 0.2

    @test length(scen_coll[3]) == 10
    t_coll = collect(scen_coll[3])
    @test length(t_coll) == 10

    # 3 operational scenarios, two single day and one for a week with hourly resolution
    @test sum(probability(s) for s in opscenarios(ts)) == 1.0
    day = SimpleTimes(24, 1)
    week = SimpleTimes(168, 1)
    ts = OperationalScenarios(3, [day, day, week], [0.1, 0.2, 0.7])

    @test first(ts) == TimeStruct.ScenarioPeriod(1, TimeStruct.SimplePeriod(1, 1), 7.0, 0.1)
    @test length(ts) == 216
    pers = []
    for sc in opscenarios(ts)
        for t in sc
            push!(pers, t)
        end
    end
    @test length(pers) == length(ts)
    @test first(pers) == first(ts)
    @test pers[1] < pers[2]
    @test isfirst(pers[25])

    # Two operational scenarios, one for a day and one for a week with hourly
    # resolution and the same probability of occuring
    ts = OperationalScenarios([day, week])

    @test first(ts) == TimeStruct.ScenarioPeriod(1, TimeStruct.SimplePeriod(1, 1), 7.0, 0.5)
    @test length(ts) == 192

    scens = opscenarios(ts)
    @test length(scens) == 2

    scen_coll = collect(scens)
    @test length(scen_coll) == 2

    @test typeof(scen_coll[2]) == TimeStruct.OperationalScenario{Int,SimpleTimes{Int}}
    @test probability(scen_coll[2]) == 0.5
    @test repr(scen_coll[1]) == "sc-1"

    @test length(scen_coll[1]) == 24

    # SimpleTimes as a single operational scenario
    ts = SimpleTimes(10, 1)
    pers = []
    for sc in opscenarios(ts)
        for t in sc
            push!(pers, t)
        end
    end
    @test length(pers) == length(ts)

    # Testing the internal constructor
    @test_throws ArgumentError OperationalScenarios(2, [day, week], [1.0])
    @test_throws ArgumentError OperationalScenarios(2, [day], [0.5, 0.5])
    msg =
        "The sum of the probability vector is given by $(2.0). " *
        "This can lead to unexpected behavior."
    @test_logs (:warn, msg) OperationalScenarios([day, day], [0.5, 1.5])
end

@testitem "RepresentativePeriods" begin
    rep =
        RepresentativePeriods(2, 8760, [0.4, 0.6], [SimpleTimes(24, 1), SimpleTimes(24, 1)])

    # Test of direct functions of `RepresentativePeriods`
    rps = collect(rep)
    @test length(rep) == length(rps)
    @test TimeStruct._total_duration(rep) == 8760
    @test TimeStruct._multiple_adj(rep, 1) == 8760 * 0.4 / 24
    @test last(rep) == rps[end]
    @test eltype(rep) == TimeStruct.ReprPeriod{TimeStruct.SimplePeriod{Int}}

    # Test of direct functions of `ReprPeriod`
    @test isfirst(rps[1])
    @test !isfirst(rps[end])
    @test duration(rps[15]) == 1
    @test multiple(rps[1]) == 8760 * 0.4 / 24
    @test multiple(rps[25]) == 8760 * 0.6 / 24
    @test probability(rps[1]) == 1
    @test rps[1] < rps[2]
    @test rps[1] < rps[25]

    # Test of direct functions of `ReprPers`
    rpers = repr_periods(rep)
    @test eltype(rpers) == TimeStruct.RepresentativePeriod{Int,SimpleTimes{Int}}
    @test last(rpers) == collect(rpers)[end]
    @test length(rpers) == 2
    index = eachindex(rpers)
    @test sum(rpers[idx] == collect(rpers)[idx] for idx in index) == 2

    # Test of direct functions of `RepresentativePeriod`
    rp = rpers[index[2]]
    @test TimeStruct._rper(rp) == 2
    @test TimeStruct.mult_repr(rp) == 8760 * 0.6 / 24
    @test eltype(rp) == TimeStruct.ReprPeriod{TimeStruct.SimplePeriod{Int}}
    @test length(rp) == 24
    index = eachindex(rp)
    @test sum(rp[idx] == collect(rp)[idx] for idx in index) == 24
    @test last(rp) == rp[24]

    # SimpleTimes as one representative period
    simple = SimpleTimes(10, 1)
    rpers = repr_periods(simple)
    pers = [t for rp in rpers for t in rp]
    @test pers == collect(simple)
    @test last(pers) == last(simple)
    @test sum(duration(t) * multiple(t) for t in pers) == 10
    @test length(rpers) == 1
    @test eltype(rpers) == TimeStruct.SingleReprPeriod{Int,SimpleTimes{Int}}
    @test last(rpers) == collect(rpers)[1]

    # Testing the internal constructor
    day = SimpleTimes(24, 1)
    @test_throws ArgumentError RepresentativePeriods(2, 8760, [1.0], [day, day])
    @test_throws ArgumentError RepresentativePeriods(2, 8760, [0.5, 0.5], [day])
    msg =
        "The sum of the `period_share` vector is given by $(2.0). " *
        "This can lead to unexpected behavior."
    @test_logs (:warn, msg) RepresentativePeriods(8760, [0.5, 1.5], [day, day])

    # Testing of the external constructors providing the same case
    ts_1 = RepresentativePeriods(2, 8760, [0.5, 0.5], [day, day])
    ts_2 = RepresentativePeriods(2, 8760, day)
    ts_3 = RepresentativePeriods(8760, [0.5, 0.5], [day, day])
    ts_4 = RepresentativePeriods(8760, [day, day])
    ts_5 = RepresentativePeriods(8760, [0.5, 0.5], day)

    fields = fieldnames(typeof(ts_1))
    @test sum(getfield(ts_1, field) == getfield(ts_2, field) for field in fields) ==
          length(fields)
    @test sum(getfield(ts_1, field) == getfield(ts_3, field) for field in fields) ==
          length(fields)
    @test sum(getfield(ts_1, field) == getfield(ts_4, field) for field in fields) ==
          length(fields)
    @test sum(getfield(ts_1, field) == getfield(ts_5, field) for field in fields) ==
          length(fields)
end

@testitem "RepresentativePeriods with units" begin
    using Unitful

    rep = RepresentativePeriods(
        2,
        1u"yr",
        [0.4, 0.6],
        [SimpleTimes(24, 1u"hr"), SimpleTimes(24, 1u"hr")],
    )

    mult1 = [multiple(t) for t in rep]
    mult2 = [multiple(t) for rp in repr_periods(rep) for t in rp]

    @test mult1 == mult2
end

@testitem "RepresentativePeriods with OperationalScenarios" begin
    day = SimpleTimes(1, 1)
    week = SimpleTimes(7, 1)
    scenarios = OperationalScenarios(2, [day, week], [0.1, 0.9])

    rep = RepresentativePeriods(2, 28, [0.7, 0.3], [scenarios, scenarios])

    @test sum(probability(t) * multiple(t) * duration(t) for t in rep) ≈ 28
    @test sum(
        probability(t) * multiple(t) * duration(t) for rp in repr_periods(rep) for t in rp
    ) ≈ 28
    @test sum(
        probability(t) * multiple(t) * duration(t) for rp in repr_periods(rep) for
        sc in opscenarios(rp) for t in sc
    ) ≈ 28

    pers = collect(rep)
    pers_rep = collect(t for rp in repr_periods(rep) for t in rp)
    pers_scen = collect(t for rp in repr_periods(rep) for sc in opscenarios(rp) for t in sc)

    @test pers == pers_rep
    @test pers == pers_scen

    @test [multiple(t) for t in pers] == [multiple(t) for t in pers_rep]
    @test [multiple(t) for t in pers] == [multiple(t) for t in pers_scen]

    # The number of scenarios is given by `len`, not by the length of the vectors
    # FIXME: `len` smaller than the vectors is unintended; replace this test with a
    #        `@test_throws ArgumentError` once the constructor rejects it
    scen_len = OperationalScenarios(2, [day, week, day], [0.1, 0.9, 0.0])
    rp_len = first(repr_periods(RepresentativePeriods(1, 28, [1.0], [scen_len])))
    @test length(opscenarios(rp_len)) == 2
    @test length(opscenarios(rp_len)) == length(collect(opscenarios(rp_len)))
    @test eachindex(opscenarios(scen_len)) == Base.OneTo(2)
    @test_throws BoundsError opscenarios(scen_len)[3]

    # Without operational scenarios
    rep_simple = RepresentativePeriods(2, 28, [0.7, 0.3], [day, week])

    pers = collect(rep_simple)
    pers_rep = collect(t for rp in repr_periods(rep_simple) for t in rp)
    pers_scen =
        collect(t for rp in repr_periods(rep_simple) for sc in opscenarios(rp) for t in sc)

    @test pers == pers_rep
    @test pers == pers_scen

    @test [multiple(t) for t in pers] == [multiple(t) for t in pers_rep]
    @test [multiple(t) for t in pers] == [multiple(t) for t in pers_scen]

    # Test with only OperationalScenarios
    pers = collect(scenarios)
    pers_rep = collect(t for rp in repr_periods(scenarios) for t in rp)
    pers_scen =
        collect(t for rp in repr_periods(scenarios) for sc in opscenarios(rp) for t in sc)

    # Test with just SimpleTimes
    simple = SimpleTimes(10, 1)

    pers = collect(simple)
    pers_rep = collect(t for rp in repr_periods(simple) for t in rp)
    pers_scen =
        collect(t for rp in repr_periods(simple) for sc in opscenarios(rp) for t in sc)

    @test pers == pers_rep
    @test pers == pers_scen
end

@testitem "RepresentativePeriods and OperationalScenarios with units" begin
    using Unitful

    day = SimpleTimes(1, 1u"d")
    week = SimpleTimes(7, 1u"d")
    scenarios = OperationalScenarios(2, [day, week], [0.1, 0.9])

    rep = RepresentativePeriods(2, 10u"wk", [0.7, 0.3], [scenarios, scenarios])

    @test sum(probability(t) * duration(t) * multiple(t) for t in rep) ≈ 70u"d"
    @test sum(
        probability(t) * duration(t) * multiple(t) for rp in repr_periods(rep) for t in rp
    ) ≈ 70u"d"
    @test sum(
        probability(t) * duration(t) * multiple(t) for rp in repr_periods(rep) for
        sc in opscenarios(rp) for t in sc
    ) ≈ 70u"d"
end

@testitem "TwoLevel" begin
    day = SimpleTimes(24, 1)
    uniform_week = TwoLevel(7, 24, day)  # 7 strategic periods, hourly resolution each day

    @test typeof(uniform_week) == TwoLevel{Int,Int,SimpleTimes{Int}}
    @test length(uniform_week) == 168

    # One year with monthly strategic periods and one day of operations for each month
    monthly_hours = 24 .* [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
    uniform_year = TwoLevel(monthly_hours, day)

    @test length(uniform_year) == 12 * 24
    @test sum(duration_strat(sp) for sp in strat_periods(uniform_year)) == 8760
    @test multiple(first(uniform_year)) == 31

    ops1 = collect(uniform_year)
    ops2 = [t for n in strat_periods(uniform_year) for t in n]
    @test length(ops1) == length(ops2)
    @test first(ops1) == first(ops2)
    for (i, op) in enumerate(ops1)
        @test op == ops2[i]
    end
    @test ops1 == ops2

    ts = TwoLevel([day, day, day])
    @test duration(first(ts)) == 1
    @test repr(first(ts)) == "sp1-t1"
    pers = collect(ts)
    @test pers[1] < pers[2]
    @test pers[24] < pers[25]

    sps = collect(strat_periods(ts))

    # Test that collect is working correctly
    ops = collect(sps[1])
    @test sum(ops[it] == op for (it, op) in enumerate(sps[1])) == 24

    # Test that the branch probability is 1
    @test all(probability_branch(sp) == 1.0 for sp in sps)
end

@testitem "TwoLevel with units" begin
    using Unitful

    dayunit = SimpleTimes(24, 1u"hr")
    tsunit = TwoLevel([31, 28, 31, 30], u"d", dayunit)
    @test multiple(first(tsunit)) == 31
    @test duration(first(tsunit)) == 1u"hr"

    sps = strat_periods(tsunit)
    @test length(sps) == 4
    sp = first(sps)
    @test duration_strat(sp) == 31u"d"
    @test length(sp) == 24
    @test multiple(first(sp)) == 31
    @test eltype(sp) <: TimeStruct.OperationalPeriod
    @test isfirst(sp)
    @test repr(sp) == "sp1"
    @test TimeStruct._strat_per(sp) == 1
end

@testitem "TwoLevel scaling" begin
    day = SimpleTimes(24, 1)
    years = [2, 2, 5, 5]
    study_period = TwoLevel(years, day; op_per_strat = 8760)

    t = first(study_period)
    @test multiple(t) == 2 * 365

    for (y, sp) in enumerate(strategic_periods(study_period))
        for t in sp
            @test multiple(t) == 365 * years[y]
        end
    end
end

@testitem "TwoLevel accumulated" begin
    day = SimpleTimes(24, 1)
    study_period = TwoLevel([2, 2, 5, 10], day)

    start_t = [0, 2, 4, 9]
    end_t = [2, 4, 9, 19]
    for (y, sp) in enumerate(strategic_periods(study_period))
        @test start_time(sp, study_period) == start_t[y]
        @test end_time(sp, study_period) == end_t[y]
        @test remaining(sp, study_period) == 19 - start_t[y]
        @test remaining(sp, strat_periods(study_period)) == 19 - start_t[y]
    end

    using Unitful
    start_t = [0, 1, 3] .* 1u"d"
    end_t = [1, 3, 7] .* 1u"d"
    study_period = TwoLevel([1u"d", 2u"d", 4u"d"], SimpleTimes(24, 1u"hr"))
    for (y, sp) in enumerate(strategic_periods(study_period))
        @test start_time(sp, study_period) == start_t[y]
        @test end_time(sp, study_period) == end_t[y]
    end
end

@testitem "TwoLevel with CalendarTimes" begin
    using Dates
    years = TwoLevel([CalendarTimes(DateTime(y, 1, 1), 12, Month(1)) for y in 2023:2032])

    @test length(years) == length(collect(years))

    dur = [duration_strat(sp) for sp in strat_periods(years)]
    @test dur[2] == 366 * 24

    sp = first(strat_periods(years))
    mths = collect(sp)

    m = mths[4]
    @test TimeStruct._oper(m) == 4
    @test duration(m) == 30 * 24
    @test TimeStruct.start_date(m.period) == DateTime(2023, 4, 1)

    scens = OperationalScenarios(4, CalendarTimes(DateTime(2023, 9, 1), 10, Hour(1)))
    ts = TwoLevel(5, 1, scens; op_per_strat = 8760)

    pers = collect(ts)
    per = pers[52]

    @test typeof(per) <: TimeStruct.OperationalPeriod
    @test TimeStruct._oper(per) == 2
    @test TimeStruct._strat_per(per) == 2
    @test TimeStruct._opscen(per) == 2

    @test multiple(per) == 8760 / 10
    @test probability(per) == 0.25
end

@testitem "TwoLevel with op scenarios" begin
    day = SimpleTimes(24, 1)
    week = SimpleTimes(168, 1)
    # One year with a strategic period per quarter and 3 operational scenarios
    opscen = OperationalScenarios(3, [day, day, week], [0.1, 0.2, 0.7])
    seasonal_year = TwoLevel(24 .* [91, 91, 91, 92], opscen)
    @test length(seasonal_year) == 864

    ops = collect(seasonal_year)
    @test ops[1] == TimeStruct.OperationalPeriod(
        1,
        TimeStruct.ScenarioPeriod(1, TimeStruct.SimplePeriod(1, 1), 7.0, 0.1),
        91.0,
    )

    @test probability(ops[34]) == 0.2
    @test multiple(ops[34]) == 91

    @test probability(ops[100]) == 0.7
    @test multiple(ops[100]) == 13

    pers = []
    for sp in strat_periods(seasonal_year)
        for sc in opscenarios(sp)
            for t in sc
                push!(pers, t)
            end
        end
    end

    pers_sp = []
    for sp in strat_periods(seasonal_year)
        for t in sp
            push!(pers_sp, t)
        end
    end
    @test issetequal(pers, pers_sp)

    @test sum(length(opscenarios(sp)) for sp in strat_periods(seasonal_year)) == 12
    @test length(pers) == length(seasonal_year)
    @test typeof(first(pers)) == typeof(first(seasonal_year))
    scen = first(opscenarios(first(strat_periods(seasonal_year))))
    @test repr(scen) == "sp1-sc1"
    #@test probability(scen) == 0.1
    per = first(scen)
    @test repr(per) == "sp1-sc1-t1"
    @test typeof(per) <: TimeStruct.OperationalPeriod

    # Test that collect is working correctly
    sps = collect(strat_periods(seasonal_year))
    ops = collect(sps[1])
    @test sum(ops[it] == op for (it, op) in enumerate(sps[1])) == 24 + 24 + 168

    # Test that operational scenarios runs without scenarios
    ts = TwoLevel(3, 10, SimpleTimes(10, 1))
    sp = first(strat_periods(ts))
    scen = first(opscenarios(sp))
    @test length(scen) == 10
    @test eltype(typeof(scen)) == TimeStruct.OperationalPeriod{TimeStruct.SimplePeriod{Int}}
    @test repr(scen) == "sp1-sc1"
    @test probability(scen) == 1.0
    per = first(scen)
    @test repr(per) == "sp1-t1"
    @test typeof(per) <: TimeStruct.OperationalPeriod

    simple = SimpleTimes(10, 2.0)
    sp = first(strat_periods(simple))
    scen = first(opscenarios(sp))
    per = first(scen)
    @test typeof(per) <: TimeStruct.SimplePeriod{Float64}

    ts = OperationalScenarios([SimpleTimes(5, 1.5), SimpleTimes(10, 1.0)], [0.9, 0.1])
    pers = [t for sp in strat_periods(ts) for sc in opscenarios(sp) for t in sc]
    pers_ts = [t for t in ts]
    @test pers == pers_ts
end

@testitem "TwoLevel with RepresentativePeriods and OperationalScenarios" begin
    day = SimpleTimes(24, 1)
    week = SimpleTimes(168, 1)

    opscen_summer = OperationalScenarios(3, [day, day, week], [0.1, 0.2, 0.7])
    opscen_winter = OperationalScenarios(2, [day, week], [0.1, 0.9])

    ts = TwoLevel(
        3,
        5 * 8760,
        RepresentativePeriods(2, 8760, [0.7, 0.3], [opscen_summer, opscen_winter]);
        op_per_strat = 1.0,
    )

    pers = collect(ts)
    @test length(pers) == length(ts)

    total_dur = sum(probability(t) * multiple(t) * duration(t) for t in ts)
    @test total_dur ≈ 3 * 5 * 8760

    pers_rp = collect(t for rp in repr_periods(ts) for t in rp)
    @test issetequal(pers, pers_rp)

    pers_rp_os = collect(t for rp in repr_periods(ts) for sc in opscenarios(rp) for t in sc)
    @test issetequal(pers, pers_rp_os)

    pers_os = collect(t for sp in strat_periods(ts) for sc in opscenarios(sp) for t in sc)
end

@testitem "SimpleTimes as TwoLevel" begin
    simple = SimpleTimes(10, 1)
    ops1 = collect(simple)
    @test length(strat_periods(simple)) == 1
    ops2 = [t for n in strat_periods(simple) for t in n]
    @test ops1 == ops2
    per = ops2[1]
    @test typeof(per) <: TimeStruct.SimplePeriod

    @test multiple_strat(first(strat_periods(simple)), first(ops1)) == 1 / 10

    ops3 = [t for sc in opscenarios(simple) for t in sc]
    @test ops1 == ops3
end

@testitem "OperationalScenarios as TwoLevel" begin
    opscens = OperationalScenarios([SimpleTimes(10, 1), SimpleTimes(5, 2)])
    ops1 = collect(opscens)
    @test length(strat_periods(opscens)) == 1
    ops2 = [t for n in strat_periods(opscens) for t in n]
    @test ops1 == ops2
    per = ops2[1]
    @test typeof(per) <: TimeStruct.ScenarioPeriod
end

@testitem "Iteration invariants" begin
    using Dates

    function test_invariants(periods)
        pers = collect(t for t in periods)
        @test sum(probability(t) * duration(t) * multiple(t) for t in pers) ≈
              TimeStruct._total_duration(periods)

        pers_rp = collect(t for rp in repr_periods(periods) for t in rp)
        @test issetequal(pers, pers_rp)

        pers_sc = collect(t for sc in opscenarios(periods) for t in sc)
        @test issetequal(pers, pers_sc)

        pers_sp = collect(t for sp in strat_periods(periods) for t in sp)
        @test issetequal(pers, pers_sp)

        pers_rp_sc =
            collect(t for rp in repr_periods(periods) for sc in opscenarios(rp) for t in sc)
        @test issetequal(pers, pers_rp_sc)

        pers_sp_rp = collect(
            t for sp in strat_periods(periods) for rp in repr_periods(sp) for t in rp
        )
        @test issetequal(pers, pers_sp_rp)

        pers_sp_sc = collect(
            t for sp in strat_periods(periods) for sc in opscenarios(sp) for t in sc
        )
        @test issetequal(pers, pers_sp_sc)

        pers_sp_rp_sc = collect(
            t for sp in strat_periods(periods) for rp in repr_periods(sp) for
            sc in opscenarios(rp) for t in sc
        )
        @test issetequal(pers, pers_sp_rp_sc)

        repr_pers = collect(rp for rp in repr_periods(periods))
        repr_pers_sp =
            collect(rp for sp in strat_periods(periods) for rp in repr_periods(sp))
        @test issetequal(repr_pers, repr_pers_sp)

        opscens = collect(sc for sc in opscenarios(periods))
        opscens_sp = collect(sc for sp in strat_periods(periods) for sc in opscenarios(sp))
        @test issetequal(opscens, opscens_sp)
        opscens_rp_sp = collect(
            sc for sp in strat_periods(periods) for rp in repr_periods(sp) for
            sc in opscenarios(rp)
        )
        @test issetequal(opscens, opscens_rp_sp)
    end

    test_invariants(SimpleTimes(10, 1))
    test_invariants(CalendarTimes(Dates.DateTime(2023, 1, 1), 12, Dates.Month(1)))
    test_invariants(OperationalScenarios(3, SimpleTimes(10, 1)))
    test_invariants(
        RepresentativePeriods(2, 10, [0.2, 0.8], [SimpleTimes(10, 1), SimpleTimes(5, 1)]),
    )
    opscen = OperationalScenarios(2, [SimpleTimes(10, 1), SimpleTimes(5, 3)], [0.4, 0.6])
    repr_op = RepresentativePeriods(2, 10, [0.2, 0.8], [opscen, opscen])
    test_invariants(repr_op)

    test_invariants(TwoLevel(5, 10, SimpleTimes(10, 1)))
    test_invariants(TwoLevel(5, 30, opscen))

    rpers = RepresentativePeriods(2, 20, [0.2, 0.8], [SimpleTimes(5, 1), SimpleTimes(5, 1)])
    two_level = TwoLevel(100, [rpers, rpers, rpers]; op_per_strat = 1.0)
    test_invariants(two_level)

    rpers = RepresentativePeriods(2, 20, [0.2, 0.8], [opscen, opscen])
    two_level = TwoLevel(100, [rpers, rpers]; op_per_strat = 1.0)
    test_invariants(two_level)
end

@testitem "Last for time structures" begin
    using Dates

    function test_last(periods)
        @test last(periods) == last(collect(periods))

        @test last(strategic_periods(periods)) == last(collect(strategic_periods(periods)))
        @test last(repr_periods(periods)) == last(collect(repr_periods(periods)))

        for sp in strategic_periods(periods)
            @test last(sp) == last(collect(sp))
            @test last(repr_periods(sp)) == last(collect(repr_periods(sp)))
            for rp in repr_periods(sp)
                @test last(rp) == last(collect(rp))
                for scen in opscenarios(rp)
                    @test last(scen) == last(collect(scen))
                end
            end
        end

        for rp in repr_periods(periods)
            @test last(rp) == last(collect(rp))
            for scen in opscenarios(rp)
                @test last(scen) == last(collect(scen))
            end
        end

        for scen in opscenarios(periods)
            @test last(scen) == last(collect(scen))
        end

        # `last` of the scenario iterators, only defined with operational scenarios
        if has_opscenarios(periods)
            for sp in strategic_periods(periods)
                @test last(opscenarios(sp)) == last(collect(opscenarios(sp)))
                for rp in repr_periods(sp)
                    @test last(opscenarios(rp)) == last(collect(opscenarios(rp)))
                end
            end
            for rp in repr_periods(periods)
                @test last(opscenarios(rp)) == last(collect(opscenarios(rp)))
            end
        end
    end

    periods = SimpleTimes(24, 1)
    test_last(periods)

    periods = CalendarTimes(Dates.DateTime(2023, 1, 1), 12, Dates.Month(1))
    test_last(periods)

    periods =
        RepresentativePeriods(2, 20, [0.2, 0.8], [SimpleTimes(5, 1), SimpleTimes(5, 1)])
    test_last(periods)

    opscen = OperationalScenarios(2, [SimpleTimes(10, 1), SimpleTimes(5, 3)], [0.4, 0.6])
    test_last(opscen)

    periods = TwoLevel(2, 1, SimpleTimes(4, 1))
    test_last(periods)

    periods = TwoLevel(2, 1, opscen)
    test_last(periods)

    rep = RepresentativePeriods(2, 20, [0.2, 0.8], [opscen, opscen])
    test_last(rep)

    periods = TwoLevel(2, 1, rep)
    test_last(periods)
end

@testmodule IterationInterface begin
    using TimeStruct, Dates, Test
    const TS = TimeStruct

    # Time structures covering all combinations of the nested structures
    function structures()
        st = SimpleTimes(3, 1)
        cal = CalendarTimes(DateTime(2024, 1, 1), 3, Hour(1))
        osc = OperationalScenarios(2, st)
        rp = RepresentativePeriods(2, 6, [0.5, 0.5], [st, st])
        rp_osc = RepresentativePeriods(2, 6, [0.5, 0.5], [osc, osc])
        ts = Any[st, cal, osc, rp, rp_osc, TwoLevel(2, 3, cal)]
        for op in [st, osc, rp, rp_osc]
            push!(ts, TwoLevel(2, 6, op), TwoLevelTree(6, [2], op))
        end
        return ts
    end

    # Time structures with sub-structures of different types
    function mixed_structures()
        st = SimpleTimes(3, 1)
        cal = CalendarTimes(DateTime(2024, 1, 1), 3, Hour(1))
        osc = OperationalScenarios(2, st)
        rp = RepresentativePeriods(2, 6, [0.5, 0.5], [st, st])
        rp_osc = RepresentativePeriods(2, 6, [0.5, 0.5], [osc, osc])
        rp_mix = RepresentativePeriods(2, 6, [0.5, 0.5], [st, osc])
        return Any[
            OperationalScenarios([SimpleTimes(3, 1.0), cal]),
            rp_mix,
            TwoLevel(6, [st, osc]),
            TwoLevel(6, [rp, rp_osc]),
            TwoLevel(2, 6, rp_mix),
            TwoLevelTree(6, [2], rp_mix),
            TwoLevelTree(TreeNode(6, st, 2, TreeNode(6, osc))),
        ]
    end

    # All structures, `TimeStructurePeriod`s, and `TimeStructIter`s reachable from `ts`
    # through iteration and the iterator functions
    function iterators(ts)
        found = Any[]
        _iterators!(found, ts)
        return found
    end
    function _iterators!(found, x)
        x isa TS.TimePeriod && return
        if x isa AbstractVector
            return foreach(e -> _iterators!(found, e), x)
        end
        push!(found, x)
        foreach(e -> _iterators!(found, e), x)
        for f in _iterator_functions(x)
            _iterators!(found, f(x))
        end
    end

    # Iterator functions for the structures nested in `x`
    function _iterator_functions(::TimeStructure)
        return (strat_periods, repr_periods, opscenarios, strategic_scenarios)
    end
    function _iterator_functions(::TS.AbstractStrategicScenario)
        return (strat_periods, repr_periods, opscenarios)
    end
    _iterator_functions(::TS.AbstractStrategicPeriod) = (repr_periods, opscenarios)
    _iterator_functions(::TS.AbstractRepresentativePeriod) = (opscenarios,)
    _iterator_functions(::TS.AbstractOperationalScenario) = ()
    _iterator_functions(_) = ()

    # Indexing of the `TimeStructIter` `x`; scenarios have no order and the nodes of a tree
    # no unique last node, hence no `x[end]`
    function test_time_struct_iter(x)
        elems = collect(x)
        n = length(x)
        @test count(_ -> true, x) == n
        @test eachindex(x) == keys(x) == Base.OneTo(n)
        @test [x[i] for i in eachindex(x)] == elems
        @test x[begin] == first(x) == elems[1]
        @test_throws BoundsError x[0]
        @test_throws BoundsError x[n+1]
        ordered = Union{TS.AbstractStrategicPeriod,TS.AbstractRepresentativePeriod}
        if x isa TS.StratTreeNodes
            @test_throws MethodError x[end]
            @test_throws MethodError last(x)
            @test [t for (_, t) in withprev(x)] == elems
        elseif eltype(typeof(x)) <: ordered
            @test x[end] == last(x) == elems[end]
            @test [t for (_, t) in withprev(x)] == elems
            @test isnothing(first(first(withprev(x))))
            @test [t for (t, _) in withnext(x)] == elems
            @test isnothing(last(collect(withnext(x)))[2])
        else
            @test_throws MethodError x[end]
        end
    end

    # Structures and periods are indexable if they contain `SimpleTimes` or `CalendarTimes`
    # directly (no linear indexing of nested structures)
    _indexable(::Union{SimpleTimes,CalendarTimes}) = true
    _indexable(sc::TS.SingleStrategicScenario) = _indexable(sc.ts)
    _indexable(::TS.StrategicScenario) = false
    function _indexable(x::TS.TimeStructurePeriod)
        return operational_type(x) <: Union{SimpleTimes,CalendarTimes}
    end
    _indexable(_) = false

    # `last` and indexing of the structure or period `x`; a tree has no unique last period
    function test_time_structure(x)
        elems = collect(x)
        if x isa TwoLevelTree
            @test_throws MethodError last(x)
        else
            @test last(x) == elems[end]
        end
        if _indexable(x)
            n = length(x)
            @test eachindex(x) == Base.OneTo(n)
            @test [x[i] for i in eachindex(x)] == elems
            @test_throws BoundsError x[0]
            @test_throws BoundsError x[n+1]
        end
    end
end

@testitem "Element types of iterators" setup = [IterationInterface] begin
    for ts in IterationInterface.structures(), x in IterationInterface.iterators(ts)
        T = eltype(typeof(x))
        @test all(e -> e isa T, x)
        @test eltype(collect(x)) == T
        # The number of nodes of a strategic scenario is a type parameter
        x isa TimeStruct.StratScens || @test isconcretetype(T)
    end
    # Sub-structures of different types give abstract element types
    for ts in IterationInterface.mixed_structures(), x in IterationInterface.iterators(ts)
        T = eltype(typeof(x))
        @test all(e -> e isa T, x)
        @test eltype(collect(x)) == T
        @test T != Any
    end
end

@testitem "Indexing of iterators" setup = [IterationInterface] begin
    structures = [IterationInterface.structures(); IterationInterface.mixed_structures()]
    for ts in structures, x in IterationInterface.iterators(ts)
        if x isa TimeStruct.TimeStructIter
            IterationInterface.test_time_struct_iter(x)
        else
            IterationInterface.test_time_structure(x)
        end
    end
    # Bounds errors of tree iterators refer to the iterator, not to the vector of nodes
    tree = TwoLevelTree(1, [2], SimpleTimes(3, 1))
    scen = first(strategic_scenarios(tree))
    for x in (strat_periods(tree), strategic_scenarios(tree), strat_periods(scen))
        @test_throws BoundsError(x, length(x) + 1) x[length(x)+1]
    end
    # `len` smaller than the vector of durations
    @test_throws BoundsError SimpleTimes(2, [1, 2, 3])[3]
end

@testitem "Ordering of strategic and representative periods" begin
    # Representative periods of strategic periods compare `(sp, rp)` lexicographically
    day = SimpleTimes(3, 1)
    rp = RepresentativePeriods(2, 6, [0.5, 0.5], [day, day])
    rps = repr_periods(TwoLevel(2, 6, rp))
    @test issorted(rps)
    @test sort(reverse(rps)) == rps
    nodes = strat_periods(TwoLevelTree(6, [2], rp))
    @test all(issorted(repr_periods(n)) for n in nodes)
    @test last(repr_periods(nodes[1])) < first(repr_periods(nodes[2]))

    # Strategic nodes: `n1 < n2` only if `n1` is an ancestor of `n2`
    tree = TwoLevelTree(2, [2, 2], day)
    nodes = collect(strat_periods(tree))
    function ancestors(n)
        anc = []
        while !isnothing(TimeStruct._parent(n))
            n = TimeStruct._parent(n)
            push!(anc, n)
        end
        return anc
    end
    for n1 in nodes, n2 in nodes
        @test (n1 < n2) == (n1 in ancestors(n2))
        @test (n1 <= n2) == (n1 == n2 || n1 in ancestors(n2))
    end
    # `sort` uses `isless`, which compares the strategic periods, so ancestors come first
    @test issorted([TimeStruct._strat_per(n) for n in sort(reverse(nodes))])
    # Start and end times only include the durations of the ancestors
    for n in nodes
        @test start_time(n, tree) == 2 * (TimeStruct._strat_per(n) - 1)
        @test end_time(n, tree) == 2 * TimeStruct._strat_per(n)
    end
end

@testitem "Multiple for time structures" begin
    function test_multiple(periods)
        m_scen = [mult_scen(osc) for osc in opscenarios(periods)]
        m_scen_repr =
            [mult_scen(osc) for rp in repr_periods(periods) for osc in opscenarios(rp)]
        m_scen_strat = [
            mult_scen(osc) for sp in strat_periods(periods) for rp in repr_periods(sp)
            for osc in opscenarios(rp)
        ]
        @test m_scen == m_scen_repr
        @test m_scen == m_scen_strat

        m_rp = [mult_repr(rp) for rp in repr_periods(periods)]
        m_rp_strat =
            [mult_repr(rp) for sp in strat_periods(periods) for rp in repr_periods(sp)]
        @test m_rp == m_rp_strat

        for sp in strat_periods(periods)
            for rp in repr_periods(sp)
                for osc in opscenarios(rp)
                    for t in osc
                        @test multiple(t) == mult_strat(sp) * mult_repr(rp) * mult_scen(osc)
                    end
                end
            end
        end
    end

    periods = SimpleTimes(24, 1)
    test_multiple(periods)

    opscen = OperationalScenarios(2, [SimpleTimes(10, 1), SimpleTimes(5, 3)], [0.4, 0.6])
    test_multiple(opscen)

    rep = RepresentativePeriods(2, 20, [0.2, 0.8], [opscen, opscen])
    test_multiple(rep)

    twolevel_simple = TwoLevel(3, 1, periods)
    test_multiple(twolevel_simple)

    twolevel_oscen = TwoLevel(2, 1, opscen)
    test_multiple(twolevel_simple)

    twolevel_rep = TwoLevel(2, 1, rep)
    test_multiple(twolevel_rep)

    regtree_simple = TwoLevelTree(5, [3, 2], periods)
    test_multiple(regtree_simple)

    regtree_opscen = TwoLevelTree(5, [3, 2], opscen)
    test_multiple(regtree_opscen)

    regtree = TwoLevelTree(
        5,
        [3, 2],
        RepresentativePeriods(2, 1, OperationalScenarios(3, SimpleTimes(5, 1))),
    )
    test_multiple(regtree)
end

@testitem "Duration invariants" begin
    #=
    day = SimpleTimes(24,1)
    @test sum(duration(sp) for sp in strat_periods(day)) == TimeStruct._total_duration(day)
    @test sum(duration(rp) for rp in repr_periods(day)) == TimeStruct._total_duration(day)
    @test sum(duration(sc) for sc in opscenarios(day)) == TimeStruct._total_duration(day)
    @test sum(duration(rp) for sp in strat_periods(day) for rp in repr_periods(sp)) == TimeStruct._total_duration(day)

    periods = TwoLevel(10, 240, day)
    @test sum(duration(sp) for sp in strat_periods(periods)) == TimeStruct._total_duration(periods)
    @test sum(duration(rp) for sp in strat_periods(periods) for rp in repr_periods(sp)) == TimeStruct._total_duration(periods)
    =#
end

@testitem "Profiles" begin
    using Unitful
    day = SimpleTimes(24, 1)

    fp = FixedProfile(12)
    @test fp[first(day)] == 12
    @test sum(fp[t] for t in day) == 12 * 24
    @test sum(fp[day]) == 12 * 24
    fpadd = fp + 4
    @test sum(fpadd[t] for t in day) == 16 * 24
    fpsub = fp - 3
    @test sum(fpsub[t] for t in day) == 9 * 24
    fpmul = 2 * fp
    @test sum(fpmul[t] for t in day) == 24 * 24
    fpdiv = fp / 4
    @test sum(fpdiv[t] for t in day) == 3 * 24

    indices = [day...][[1, 6]]
    @test fp[indices...] == [12, 12]
    @test fp[indices] == [12, 12]

    @test_throws ErrorException fp["dummy"]

    fpunit = FixedProfile(12, u"kg")
    @test fpunit[first(day)] == 12u"kg"

    op = OperationalProfile([2, 2, 2, 2, 1])
    @test sum(op[t] for t in day) == 4 * 2 + 20 * 1
    @test sum(op[day]) == 4 * 2 + 20 * 1
    @test op[TimeStruct.SimplePeriod(7, 1)] == 1
    opunit = OperationalProfile([2, 3, 4], u"m/s")
    @test opunit[TimeStruct.SimplePeriod(6, 1)] == 4u"m/s"
    opadd = op + 1
    @test sum(opadd[t] for t in day) == sum(op[t] for t in day) + 24
    opmin = op - 1
    @test sum(opmin[t] for t in day) == sum(op[t] for t in day) - 24
    opmul = 4 * op
    @test opmul[first(day)] == 8
    opdiv = op / 4.0
    @test opdiv[first(day)] == 0.5

    @test op[indices...] == [2, 1]
    @test op[indices] == [2, 1]

    @test_throws ErrorException op["dummy"]

    @test sum(fp[t_inv] == 12 for t_inv in strat_periods(day)) == 1

    ts = TwoLevel(5, 168, SimpleTimes(7, 24))
    spers = strat_periods(ts)
    p1 = first(ts)
    @test sum(fp[t] for t in ts) == 12.0 * length(ts)

    sp1 = StrategicProfile([fp])
    @test sum(sp1[t] for t in ts) == 12.0 * length(ts)
    @test sum(sp1[ts]) == 12.0 * length(ts)
    @test sum(sp1[spers]) == 12.0 * length(spers)
    sp2 = StrategicProfile([op, op, fp])
    @test sum(sp2[t] for t in ts) == 2 * 11 + 3 * 84
    @test sum(sp2[ts]) == 2 * 11 + 3 * 84
    @test_throws ErrorException sp2[spers[1]]
    spadd = 1 + sp2
    @test spadd[p1] == 3
    spmin = sp2 - 3
    @test spmin[p1] == -1
    spmul = sp2 * 2
    @test spmul[p1] == 4
    spdiv = sp2 / 2
    @test spdiv[p1] == 1
    sp3 = StrategicProfile([1u"kg", 3u"kg", 5u"kg"])
    @test sp3[p1] == 1u"kg"

    indices = [ts...][[10, 20, 30]]
    @test sp2[indices...] == [2, 12, 12]
    @test sp2[indices] == [2, 12, 12]

    @test_throws ErrorException sp1["dummy"]

    tsc = TwoLevel(3, 168, OperationalScenarios(3, SimpleTimes(7, 24)))
    spers = strat_periods(tsc)
    opscens = opscenarios(tsc)
    @test sum(fp[t] for t in tsc) == 12.0 * length(tsc)
    @test sum(fp[tsc]) == 12.0 * length(tsc)
    @test sum(fp[opscens]) == 12.0 * length(opscens)
    scp = ScenarioProfile([op, 2 * op, 3 * op])
    @test sum(scp[t] for t in tsc) == 3 * (11 + 2 * 11 + 3 * 11)
    @test sum(scp[tsc]) == 3 * (11 + 2 * 11 + 3 * 11)
    @test_throws ErrorException scp[spers[1]]
    @test_throws ErrorException scp[opscens[1]]
    @test_throws ErrorException scp["dummy"]

    scp2 = ScenarioProfile([
        OperationalProfile([1, 1, 2]),
        FixedProfile(3),
        OperationalProfile([4, 5]),
    ])
    @test sum(scp2[t] for t in tsc) == 201
    @test sum(scp2[tsc]) == 201

    ssp = StrategicProfile([scp, scp2])
    @test sum(ssp[t] for t in tsc) == 200

    sspadd = ssp + 1
    @test sum(sspadd[t] for t in tsc) == 200 + length(tsc)
    sspmin = ssp - 1
    @test sum(sspmin[t] for t in tsc) == 200 - length(tsc)
    sspmul = ssp * 2.5
    @test sum(sspmul[t] for t in tsc) == 200 * 2.5
    sspdiv = ssp / 0.5
    @test sum(sspdiv[t] for t in tsc) == 200 / 0.5
end

@testitem "Profiles with Bool values" begin
    op = OperationalProfile([true, false])
    @test convert(OperationalProfile{Bool}, op) === op
    @test TimeStruct._internal_convert(Bool, op) === op

    op_bool = convert(OperationalProfile{Bool}, OperationalProfile([1, 0]))
    @test isa(op_bool, OperationalProfile{Bool})
    @test op_bool.vals == [true, false]
    op_bool = TimeStruct._internal_convert(Bool, OperationalProfile([1, 0]))
    @test isa(op_bool, OperationalProfile{Bool})
    @test op_bool.vals == [true, false]

    op_float = convert(OperationalProfile{Float64}, OperationalProfile([1, 2]))
    @test isa(op_float, OperationalProfile{Float64})
    @test op_float.vals == [1.0, 2.0]

    ts = TwoLevel(2, 1, SimpleTimes(2, 1))
    sp = StrategicProfile([
        OperationalProfile([true, false]),
        OperationalProfile([false, true]),
    ])
    @test TimeStruct.profilevaluetype(sp) == Bool
    @test [sp[t] for t in ts] == [true, false, false, true]

    v = [OperationalProfile([true, false]), OperationalProfile([false, true])]
    @test isa(v, Vector{OperationalProfile{Bool}})

    pp = PartitionProfile([true, false])
    @test TimeStruct._internal_convert(Bool, pp) === pp
    pp_int = TimeStruct._internal_convert(Int, pp)
    @test isa(pp_int, PartitionProfile{Int})
    @test pp_int.vals == [1, 0]
    sp = StrategicProfile([pp, PartitionProfile([2, 3])])
    @test isa(sp, StrategicProfile{Int,PartitionProfile{Int}})
    sp = StrategicProfile([PartitionProfile([1, 2]), FixedProfile(1.0)])
    @test TimeStruct.profilevaluetype(sp) == Float64
    @test sp.vals[1].vals == [1.0, 2.0]

    op_mult = op * true
    @test isa(op_mult, OperationalProfile{Bool})
    @test op_mult.vals == [true, false]
    @test (false * op).vals == [false, false]
    pp_mult = pp * true
    @test isa(pp_mult, PartitionProfile{Bool})
    @test pp_mult.vals == [true, false]
    exp_vals = [true, false, true, false]
    @test [(StrategicProfile([op]) * true)[t] for t in ts] == exp_vals
    @test [(ScenarioProfile([op]) * true)[t] for t in ts] == exp_vals
    @test [(RepresentativeProfile([op]) * true)[t] for t in ts] == exp_vals
    ssp = StrategicStochasticProfile([[op]]) * true
    @test isa(ssp, StrategicStochasticProfile{Bool,OperationalProfile{Bool}})

    bits = [1, 0] .> 0
    op_bits = OperationalProfile(bits)
    @test isa(op_bits, OperationalProfile{Bool})
    @test [op_bits[t] for t in ts] == [true, false, true, false]
    @test isa(PartitionProfile(bits), PartitionProfile{Bool})
    sp_bits = StrategicProfile(bits)
    @test isa(sp_bits, StrategicProfile{Bool,FixedProfile{Bool}})
    @test [sp_bits[t] for t in ts] == [true, true, false, false]
    @test isa(ScenarioProfile(bits), ScenarioProfile{Bool,FixedProfile{Bool}})
    @test isa(RepresentativeProfile(bits), RepresentativeProfile{Bool,FixedProfile{Bool}})
    ssp_bits = StrategicStochasticProfile([bits, [0, 1] .> 0])
    @test isa(ssp_bits, StrategicStochasticProfile{Bool,FixedProfile{Bool}})
end

@testitem "TreeNode constructors" begin
    # Different structures to be used
    day = SimpleTimes(24, 1)
    week = SimpleTimes(168, 1)
    oscs = OperationalScenarios(2, week)
    rps = RepresentativePeriods(2, 1, day)

    leaf_node = TreeNode(2, day)
    @test leaf_node.duration == 2
    @test leaf_node.ts == day
    @test leaf_node.probability == [1]
    @test leaf_node.children == [nothing]

    lin_node = TreeNode(5, week, leaf_node)
    @test lin_node.duration == 5
    @test lin_node.ts == week
    @test lin_node.probability == [1]
    @test lin_node.children == [leaf_node]

    all_equal_node = TreeNode(10, oscs, 3, leaf_node)
    @test all_equal_node.duration == 10
    @test all_equal_node.ts == oscs
    @test all_equal_node.probability == [1, 1, 1] / 3
    @test all_equal_node.children == [leaf_node, leaf_node, leaf_node]

    prob_equal_node = TreeNode(20, rps, [leaf_node, lin_node])
    @test prob_equal_node.duration == 20
    @test prob_equal_node.ts == rps
    @test prob_equal_node.probability == [1, 1] / 2
    @test prob_equal_node.children == [leaf_node, lin_node]

    children_equal_node = TreeNode(20, rps, [0.6, 0.4], leaf_node)
    @test children_equal_node.duration == 20
    @test children_equal_node.ts == rps
    @test children_equal_node.probability == [0.6, 0.4]
    @test children_equal_node.children == [leaf_node, leaf_node]

    unequal_node = TreeNode(25, day, [0.3, 0.7], [leaf_node, lin_node])
    @test unequal_node.duration == 25
    @test unequal_node.ts == day
    @test unequal_node.probability == [0.3, 0.7]
    @test unequal_node.children == [leaf_node, lin_node]

    @test_throws ArgumentError TreeNode(25, day, [0.3], [leaf_node, lin_node])
    msg =
        "The sum of the probability vector is given by 0.8. " *
        "This can lead to unexpected behavior."
    @test_logs (:warn, msg) TreeNode(25, day, [0.5, 0.3], lin_node)
end

@testitem "TwoLevelTree constructors" begin
    # Declare the individual time structure
    day = SimpleTimes(24, 1)

    # Regular tree with 3 strategic periods of duration 5, 3 branches for the second strategic
    # period, and 6 branchs in the thirdand forth strategic period
    regtree_1 = TwoLevelTree(5, [3, 2, 1], day)
    regtree_2 = regular_tree(5, [3, 2, 1], day)

    # Equivalent structure using `TreeNode` and the different constructors
    regtree_3 = TwoLevelTree(
        TreeNode(
            5,
            day,
            [
                TreeNode(5, day, 2, TreeNode(5, day, TreeNode(5, day)))
                TreeNode(5, day, [0.5, 0.5], TreeNode(5, day, TreeNode(5, day)))
                TreeNode(
                    5,
                    day,
                    [
                        TreeNode(5, day, TreeNode(5, day)),
                        TreeNode(5, day, TreeNode(5, day)),
                    ],
                )
            ],
        ),
    )

    # Test that they are equivalent
    # The test on TwoLevelTree level is not working, even though all fields are equal
    regtree_1.len == regtree_2.len
    regtree_1.root == regtree_2.root
    regtree_1.nodes == regtree_2.nodes
    regtree_1.op_per_strat == regtree_2.op_per_strat
    regtree_1.len == regtree_3.len
    regtree_1.root == regtree_3.root
    regtree_1.nodes == regtree_3.nodes
    regtree_1.op_per_strat == regtree_3.op_per_strat
end

# Function for testing all iterators. Can be beneficial for all other tests as well
@testmodule TwoLevelTreeTest begin
    using TimeStruct, Test
    function fun(ts, n_sp, n_op; n_sc = nothing, n_rp = nothing)
        if isnothing(n_rp)
            n_rp = n_sp
        end
        if isnothing(n_sc)
            n_sc = n_rp
        end

        # Test the invariants for operational periods
        sps = strat_periods(ts)
        ops_inv = Array{Any}(nothing, 8)
        ops_inv[1] = collect(ts)
        ops_inv[2] = [t for sp in sps for t in sp]

        ops_inv[3] = [t for rp in repr_periods(ts) for t in rp]
        ops_inv[4] = [t for sp in sps for rp in repr_periods(sp) for t in rp]

        ops_inv[5] = [t for sc in opscenarios(ts) for t in sc]
        ops_inv[6] = [t for sp in sps for sc in opscenarios(sp) for t in sc]
        ops_inv[7] = [t for rp in repr_periods(ts) for sc in opscenarios(rp) for t in sc]
        ops_inv[8] = [
            t for sp in sps for rp in repr_periods(sp) for sc in opscenarios(rp) for t in sc
        ]

        for ops in ops_inv
            @test length(ops) == n_op
        end
        for (i, op) in enumerate(ops_inv[1])
            for ops in ops_inv[2:end]
                @test op == ops[i]
            end
        end

        # Test the invariants for operational scenarios
        oscs_inv = Array{Any}(nothing, 4)
        oscs_inv[1] = [osc for osc in opscenarios(ts)]
        oscs_inv[2] = [osc for sp in sps for osc in opscenarios(sp)]

        oscs_inv[3] = [osc for rp in repr_periods(ts) for osc in opscenarios(rp)]
        oscs_inv[4] =
            [osc for sp in sps for rp in repr_periods(sp) for osc in opscenarios(rp)]

        for oscs in oscs_inv
            @test length(oscs) == n_sc
        end
        for (i, osc) in enumerate(oscs_inv[1])
            for oscs in oscs_inv[2:end]
                @test osc === oscs[i]
            end
        end

        # Test the invariants for representative periods
        rps_inv = Array{Any}(nothing, 2)

        rps_inv[1] = [rp for rp in repr_periods(ts)]
        rps_inv[2] = [rp for sp in sps for rp in repr_periods(sp)]

        for rps in rps_inv
            @test length(rps) == n_rp
        end
        for (i, rp) in enumerate(rps_inv[1])
            for rps in rps_inv[2:end]
                @test rp == rps[i]
            end
        end

        # Test probabilities of operational scenarios
        p_prob = Array{Any}(nothing, 2)
        p_prob[1] = [probability(osc) for osc in oscs_inv[1]]
        for oscs in oscs_inv[2:end]
            @test [probability(osc) for osc in oscs] == p_prob[1]
        end
        p_scen = Array{Any}(nothing, 2)
        p_scen[1] = [probability_scen(osc) for osc in oscs_inv[1]]
        for oscs in oscs_inv[2:end]
            @test [probability_scen(osc) for osc in oscs] == p_scen[1]
        end
        p_branch = Array{Any}(nothing, 2)
        p_branch[1] = [probability_branch(osc) for osc in oscs_inv[1]]
        for oscs in oscs_inv[2:end]
            @test [probability_branch(osc) for osc in oscs] == p_branch[1]
        end
        return ops_inv[1]
    end
end

@testitem "TwoLevelTree with SimpleTimes" setup = [TwoLevelTreeTest] begin
    regtree = TwoLevelTree(5, [3, 2], SimpleTimes(5, 1))
    n_sp = 10
    n_op = n_sp * 5

    @test all(TimeStruct._multiple_adj(regtree, t) == 1 for t in 1:n_sp)

    ops = TwoLevelTreeTest.fun(regtree, n_sp, n_op)

    op = ops[31]
    @test TimeStruct._opscen(op) == 1
    @test TimeStruct._strat_per(op) == 3
    @test TimeStruct._branch(op) == 4
    @test TimeStruct._oper(op) == 1
    @test TimeStruct._rper(op) == 1
    @test duration(op) == 1
    @test probability(op) == 1 / 6
    @test op isa eltype(typeof(regtree))
    @test repr(op) == "sp3-br4-t1"
    @test op < ops[32]
    @test ops[4] < op
    @test TimeStruct.StrategicTreeIndexable(typeof(op)) == TimeStruct.HasStratTreeIndex()

    nodes = strat_nodes(regtree)
    for sp in 1:3
        @test sum(probability_branch(n) for n in nodes if n.sp == sp) ≈ 1.0
    end
    node = nodes[2]
    @test length(node) == 5
    @test first(node) isa eltype(typeof(node))
    @test repr(node) == "sp2-br1"
    @test all(multiple_strat(node, t) ≈ 0.2 for t in node)
    @test TimeStruct.StrategicTreeIndexable(typeof(node)) == TimeStruct.HasStratTreeIndex()

    # Test helper functions
    leaves = TimeStruct.leaves(regtree)
    @test length(leaves) == n_leaves(regtree)
    @test leaves[3] == TimeStruct.get_leaf(regtree, 3)
    @test n_branches(regtree, 2) == 3
    @test n_branches(regtree, 3) == 6

    @test n_children(regtree.root, regtree) == 3
    @test TimeStruct.children(regtree.root, regtree) == regtree.nodes[[2, 5, 8]]
    @test TimeStruct.get_strat_node(regtree, 2, 1) == regtree.nodes[2]
    @test TimeStruct.get_strat_node(regtree, 3, 2) == regtree.nodes[4]
    @test TimeStruct.get_strat_node(regtree, 3, 3) == regtree.nodes[6]
    @test TimeStruct.get_strat_node(regtree, 3, 6) == regtree.nodes[10]
    @test_throws ErrorException TimeStruct.get_strat_node(regtree, 3, 8)
    @test_throws ErrorException TimeStruct.get_strat_node(regtree, 4, 1)

    @test n_strat_per(regtree) == 3

    # Test strategic periods
    sps = strat_periods(regtree)
    @test eltype(sps) == typeof(node)
    @test sps[2] == node

    # Test strategic scenarios
    scens = collect(strategic_scenarios(regtree))
    @test length(strategic_scenarios(regtree)) == n_leaves(regtree)
    @test length(scens[2].nodes) == regtree.len
    @test last(scens[1]) == last(regtree.nodes[3])
    @test scens[3].nodes[1] == regtree.nodes[1]

    ssp = StrategicStochasticProfile([[10], [11, 12, 13], [20, 21, 22, 23, 30, 40]])

    @test ssp[nodes[3]] == 20
    @test ssp[nodes[8]] == 13

    price1 = OperationalProfile([1, 2, 2, 5, 6])
    price2 = FixedProfile(4)

    dsp = StrategicStochasticProfile([
        [price1],
        [price1, price2, price2],
        [price1, price2, price2, price1, price2, price2],
    ])
    @test dsp[ops[4]] == 5
end

@testitem "TwoLevelTree with OperationalScenarios" setup = [TwoLevelTreeTest] begin
    regtree = TwoLevelTree(5, [3, 2], OperationalScenarios(3, SimpleTimes(5, 1)))
    n_sp = 10
    n_sc = n_sp * 3
    n_op = n_sc * 5
    TwoLevelTreeTest.fun(regtree, n_sp, n_op; n_sc)
end

@testitem "TwoLevelTree with RepresentativePeriods" setup = [TwoLevelTreeTest] begin
    regtree = TwoLevelTree(5, [3, 2], RepresentativePeriods(2, 1, SimpleTimes(5, 1)))
    n_sp = 10
    n_rp = n_sp * 2
    n_op = n_rp * 5
    TwoLevelTreeTest.fun(regtree, n_sp, n_op; n_rp)
end

@testitem "TwoLevelTree with RepresentativePeriods and OperationalScenarios" setup =
    [TwoLevelTreeTest] begin
    regtree = TwoLevelTree(
        5,
        [3, 2],
        RepresentativePeriods(2, 1, OperationalScenarios(3, SimpleTimes(5, 1))),
    )
    n_sp = 10
    n_rp = n_sp * 2
    n_sc = n_rp * 3
    n_op = n_sc * 5
    TwoLevelTreeTest.fun(regtree, n_sp, n_op; n_sc, n_rp)
end

@testitem "Strategic scenarios with TwoLevelTree" begin
    const TS = TimeStruct
    oper_scens = OperationalScenarios(3, SimpleTimes(5, 1))
    regtree = TwoLevelTree(5, [3, 2], oper_scens)
    scens = strategic_scenarios(regtree)

    # Test general functionality
    @test eltype(scens) <: TS.StrategicScenario
    @test length(scens) == 6
    @test last(scens) == scens[6]
    @test eachindex(scens) == Base.OneTo(6)

    # Test that the strategic periods are correct
    sps = strat_periods(regtree)
    sps_scens = strat_periods(scens)
    sps_scen_1 = strat_periods(first(scens))
    @test sps == sps_scens
    @test all(sps1 === sps2 for (sps1, sps2) in zip(sps_scen_1, collect(sps)[1:3]))
    @test last(sps_scen_1) == collect(sps)[3]
    @test isa(sps_scen_1, TS.ScenTreeNodes)

    # Test that the representative periods are correct
    rps = repr_periods(regtree)
    rps_scens = repr_periods(scens)
    rps_scen_1 = repr_periods(first(scens))
    @test rps == rps_scens
    @test all(rps1 === rps2 for (rps1, rps2) in zip(rps_scen_1, rps[1:9]))

    # Test that the operational scenarios are correct
    oscs = opscenarios(regtree)
    oscs_scens = opscenarios(scens)
    oscs_scen_1 = opscenarios(first(scens))
    @test oscs == oscs_scens
    @test all(oscs1 === oscs2 for (oscs1, oscs2) in zip(oscs_scen_1, oscs[1:3]))

    # Test that the operational scenarios are correct when using representative periods
    rep_pers = RepresentativePeriods(20, [0.25, 0.25, 0.25, 0.25], oper_scens)
    regtree_rp = TwoLevelTree(5, [3, 2], rep_pers)
    scens_rp = strategic_scenarios(regtree_rp)
    oscs_rp = opscenarios(regtree_rp)
    oscs_rp_scens = opscenarios(scens_rp)
    oscs_rp_scen_1 = opscenarios(first(scens_rp))
    @test oscs_rp == oscs_rp_scens
    @test all(oscs1 === oscs2 for (oscs1, oscs2) in zip(oscs_rp_scen_1, oscs_rp[1:3]))

    # Test that the tree periods are correct
    ops_scen_1 = first(scens)
    @test length(ops_scen_1) == 45
    @test last(ops_scen_1) == collect(regtree)[45]
    @test all(tp1 === tp2 for (tp1, tp2) in zip(ops_scen_1, collect(regtree)[1:45]))
    InnerPeriod = TS.ScenarioPeriod{TS.SimplePeriod{Int64}}
    @test isa(first(ops_scen_1), TS.TreePeriod{InnerPeriod})

    ops_rp_scen_1 = first(scens_rp)
    @test length(ops_rp_scen_1) == 180
    @test last(ops_rp_scen_1) == collect(regtree_rp)[180]
    @test all(tp1 === tp2 for (tp1, tp2) in zip(ops_rp_scen_1, collect(regtree_rp)[1:180]))
    @test isa(first(ops_rp_scen_1), TS.TreePeriod{TS.ReprPeriod{InnerPeriod}})

    # Test some additional functionality
    for (k, sc) in enumerate(scens)
        @test length(sc) == length(collect(sc))
        @test repr(sc) == "scen$(k)"
        @test eltype(typeof(sc)) == eltype(typeof(regtree))
    end

    # Test that non regular structures are working
    day = SimpleTimes(24, 1)
    week = SimpleTimes(168, 1)
    scen = OperationalScenarios(2, [day, week], [7, 1]/8)
    rpers = RepresentativePeriods(4, 8760, scen)

    ts = TwoLevelTree(
        TreeNode(
            5,
            rpers,
            [0.7, 0.05, 0.1, 0.15],
            [
                TreeNode(5, rpers, TreeNode(5, rpers, TreeNode(5, week))),
                TreeNode(2, week, TreeNode(8, week, TreeNode(5, week))),
                TreeNode(
                    4,
                    scen,
                    [
                        TreeNode(6, week, TreeNode(5, week)),
                        TreeNode(6, week, 2, TreeNode(5, week)),
                    ],
                ),
                TreeNode(5, rpers, 2, TreeNode(8, rpers, TreeNode(5, week))),
            ],
        ),
        ;
        op_per_strat = 8760.0,
    )

    # Test that the strategic periods are correct
    sps = strat_periods(ts)
    scens = strategic_scenarios(ts)
    sps_scens = strat_periods(scens)
    sps_scen_1 = strat_periods(first(scens))
    @test sps == sps_scens
    @test all(sps1 === sps2 for (sps1, sps2) in zip(sps_scen_1, collect(sps)[1:3]))
    @test last(sps_scen_1) == collect(sps)[4]
    @test isa(sps_scen_1, TS.ScenTreeNodes)
end

@testitem "Strategic scenarios with TwoLevel" begin
    const TS = TimeStruct
    two_level = TwoLevel(5, 10, SimpleTimes(10, 1))
    sps = strat_periods(two_level)

    # Test the Indexing
    @test TS.StrategicTreeIndexable(typeof(first(sps))) == TS.NoStratTreeIndex()
    @test TS.StrategicTreeIndexable(typeof(first(first(sps)))) == TS.HasStratTreeIndex()

    # Test that we get the correct types and that their utilities are working
    scens = strategic_scenarios(two_level)
    @test isa(scens, TS.SingleStrategicScenarioWrapper{Int64,typeof(two_level)})
    @test length(scens) == 1
    @test eltype(scens) == TS.SingleStrategicScenario{Int64,typeof(two_level)}
    @test last(scens) == first(scens)

    scen = first(scens)
    @test isa(scen, TS.SingleStrategicScenario{Int64,typeof(two_level)})
    @test length(scen) == 10 * 5
    @test eltype(scen) == TS.OperationalPeriod{TS.SimplePeriod{Int64}}
    @test last(scen) == last(two_level)
    @test all(op1 === op2 for (op1, op2) in zip(scen, two_level))

    # Test that the iteration utilities are working
    @test all(t_scen == t for (t_scen, t) in zip(scen, two_level))

    # Test the iterators
    @test strat_periods(two_level) === strat_periods(scens)
    @test strat_periods(two_level) === strat_periods(scen)
    @test length(strat_periods(scens)) == 5
    @test length(strat_periods(scen)) == 5
    @test repr_periods(two_level) == repr_periods(scens) == repr_periods(scen)
    @test opscenarios(two_level) == opscenarios(scens) == opscenarios(scen)

    # Test the iterators with representative periods and operational scenarios
    osc = OperationalScenarios(2, SimpleTimes(3, 1))
    rp = RepresentativePeriods(2, 6, [0.5, 0.5], [osc, osc])
    two_level = TwoLevel(2, 6, rp)
    scens = strategic_scenarios(two_level)
    scen = first(scens)
    @test length(repr_periods(scens)) == length(repr_periods(scen)) == 4
    @test repr_periods(two_level) == repr_periods(scens) == repr_periods(scen)
    @test length(opscenarios(scens)) == length(opscenarios(scen)) == 8
    @test opscenarios(two_level) == opscenarios(scens) == opscenarios(scen)

    # Test the iterators without strategic periods
    scen = first(strategic_scenarios(rp))
    @test repr_periods(scen) === repr_periods(rp)
    @test opscenarios(scen) == opscenarios(rp)
end

@testitem "Profiles constructors" begin
    # Checking the input type
    @test_throws ArgumentError FixedProfile(["wrong_input"])
    @test_throws ArgumentError OperationalProfile([["wrong_input"]])
    @test_throws ArgumentError ScenarioProfile([OperationalProfile([["wrong_input"]])])
    @test_throws ArgumentError RepresentativeProfile([
        OperationalProfile([["wrong_input"]]),
    ])
    @test_throws ArgumentError StrategicProfile([OperationalProfile([["wrong_input"]])])
    @test_throws ArgumentError StrategicStochasticProfile([[[
        OperationalProfile([["wrong_input"]]),
    ]]])
end

@testitem "Profiles and strategic periods" begin
    profile = StrategicProfile([1, 2, 3])

    simple = SimpleTimes(10, 1)
    sp = first(strat_periods(simple))

    @test profile[sp] == 1

    ts = TwoLevel(3, 5, SimpleTimes(5, 1))
    vals = collect(profile[sp] for sp in strat_periods(ts))
    @test vals == [1, 2, 3]

    rpers = RepresentativePeriods(2, 5, [0.6, 0.4], [SimpleTimes(5, 1), SimpleTimes(5, 1)])
    ts = TwoLevel(3, 5, rpers)

    vals = collect(profile[sp] for sp in strat_periods(ts))
    @test vals == [1, 2, 3]
end

@testitem "Profiles and representative periods" begin
    profile = RepresentativeProfile([FixedProfile(1), FixedProfile(2), FixedProfile(3)])

    simple = SimpleTimes(10, 1)
    rp = first(repr_periods(simple))

    @test profile[rp] == 1

    ts = TwoLevel(3, 5, SimpleTimes(5, 1))
    vals = collect(profile[rp] for rp in repr_periods(ts))
    @test vals == [1, 1, 1]

    rpers = RepresentativePeriods(2, 5, [0.6, 0.4], [SimpleTimes(5, 1), SimpleTimes(5, 1)])
    ts = TwoLevel(3, 5, rpers)

    vals = collect(profile[rp] for rp in repr_periods(ts))
    @test vals == [1, 2, 1, 2, 1, 2]

    vals2 = profile[repr_periods(ts)]
    @test vals2 == vals

    sprofile = StrategicProfile([profile, 2 * profile, 3 * profile])
    vals = collect(sprofile[rp] for rp in repr_periods(ts))
    @test vals == [1, 2, 2, 4, 3, 6]
end

@testitem "Profiles and operational scenarios" begin
    profile = ScenarioProfile([FixedProfile(1), FixedProfile(2), FixedProfile(3)])

    simple = SimpleTimes(10, 1)
    sc = first(opscenarios(simple))

    @test profile[sc] == 1

    ts = TwoLevel(3, 5, SimpleTimes(5, 1))
    vals = collect(profile[sc] for sc in opscenarios(ts))
    @test vals == [1, 1, 1]

    oscen = OperationalScenarios([SimpleTimes(5, 1), SimpleTimes(5, 1)])
    rpers = RepresentativePeriods(2, 5, [0.6, 0.4], [oscen, oscen])
    ts = TwoLevel(3, 5, rpers)

    vals = collect(profile[sc] for sc in opscenarios(ts))
    @test vals == [1, 2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2]

    rprofile = RepresentativeProfile([profile, profile + 2])
    sprofile = StrategicProfile([rprofile, 2 * rprofile, 3 * rprofile])
    vals = collect(sprofile[sc] for sc in opscenarios(ts))
    @test vals == [1, 2, 3, 4, 2, 4, 6, 8, 3, 6, 9, 12]
end

@testitem "Profiles and partitions" begin
    # Declaration of the time profiles
    pp = PartitionProfile([3, 1, 2])
    pp_vals = [3, 1, 2]

    scp1 = ScenarioProfile([3, 1])
    scp1_vals = [3, 3, 3, 1, 1, 1]
    scp2 = ScenarioProfile([pp, pp+10])
    scp2_vals = [3, 1, 2, 13, 11, 12]

    rp1 = RepresentativeProfile([3, 1])
    rp1_vals(x::Int) = vcat(ones(Int64, x)*3, ones(Int64, x))
    rp2 = RepresentativeProfile([pp, pp+100])
    rp2_vals(x::Int) = vcat(repeat(pp_vals, x), repeat(pp_vals .+ 100, x))
    rp3 = RepresentativeProfile([scp1, scp1+100])
    rp3_vals = vcat(scp1_vals, scp1_vals .+ 100)
    rp4 = RepresentativeProfile([scp2, scp2+100])
    rp4_vals = vcat(scp2_vals, scp2_vals .+ 100)

    sp1 = StrategicProfile([3, 1])
    sp1_vals(x::Int) = vcat(ones(Int64, x)*3, ones(Int64, x))
    sp2 = StrategicProfile([pp, pp+1000])
    sp2_vals(x::Int) = vcat(repeat(pp_vals, x), repeat(pp_vals .+ 1000, x))
    sp3 = StrategicProfile([scp1, scp1+1000])
    sp3_vals(x::Int) = vcat(repeat(scp1_vals, x), repeat(scp1_vals .+ 1000, x))
    sp4 = StrategicProfile([scp2, scp2+1000])
    sp4_vals(x::Int) = vcat(repeat(scp2_vals, x), repeat(scp2_vals .+ 1000, x))
    sp5 = StrategicProfile([rp1, rp1+1000])
    sp5_vals(x::Int) = vcat(rp1_vals(x), rp1_vals(x) .+ 1000)
    sp6 = StrategicProfile([rp2, rp2+1000])
    sp6_vals(x::Int) = vcat(rp2_vals(x), rp2_vals(x) .+ 1000)
    sp7 = StrategicProfile([rp3, rp3+1000])
    sp8 = StrategicProfile([rp4, rp4+1000])

    sn1 = StrategicStochasticProfile([[1], [21, 22]])
    sn1_vals(x::Int) = vcat(ones(Int, x)*1, ones(Int, x)*21, ones(Int, x)*22)
    sn2 = StrategicStochasticProfile([[pp], [pp+1000, pp+1500]])
    sn2_vals(x::Int) =
        vcat(repeat(pp_vals, x), repeat(pp_vals .+ 1000, x), repeat(pp_vals .+ 1500, x))

    # Declaration of the core time structures and utilities
    st = SimpleTimes(6, 2)
    oscs = OperationalScenarios(2, st)
    rps1 = RepresentativePeriods(2, 1, st)
    rps2 = RepresentativePeriods(2, 1, oscs)
    pd_fun(ts) = partition_duration(ts, 4)

    # Tests for an operational scenarios time structure
    @test collect(pp[pd] for pd in pd_fun(oscs)) == repeat(pp_vals, 2)
    @test collect(scp1[pd] for pd in pd_fun(oscs)) == scp1_vals
    @test collect(scp2[pd] for pd in pd_fun(oscs)) == scp2_vals

    # Tests for an representative periods time structure
    @test collect(pp[pd] for pd in pd_fun(rps1)) == repeat(pp_vals, 2)
    @test collect(rp1[pd] for pd in pd_fun(rps1)) == rp1_vals(3)
    @test collect(rp2[pd] for pd in pd_fun(rps1)) == rp2_vals(1)

    # Tests for an representative periods time structure with operational scenarios
    @test collect(pp[pd] for pd in pd_fun(rps2)) == repeat(pp_vals, 4)
    @test collect(scp1[pd] for pd in pd_fun(rps2)) == repeat(scp1_vals, 2)
    @test collect(scp2[pd] for pd in pd_fun(rps2)) == repeat(scp2_vals, 2)
    @test collect(rp1[pd] for pd in pd_fun(rps2)) == rp1_vals(6)
    @test collect(rp2[pd] for pd in pd_fun(rps2)) == rp2_vals(2)
    @test collect(rp3[pd] for pd in pd_fun(rps2)) == rp3_vals
    @test collect(rp4[pd] for pd in pd_fun(rps2)) == rp4_vals

    # Tests for a TwoLevel time structure
    ts = TwoLevel(2, 1, st)

    @test collect(pp[pd] for pd in pd_fun(ts)) == repeat(pp_vals, 2)
    @test collect(sp1[pd] for pd in pd_fun(ts)) == sp1_vals(3)
    @test collect(sp2[pd] for pd in pd_fun(ts)) == sp2_vals(1)

    # Tests for a TwoLevel time structure with
    # operational scenarios
    ts = TwoLevel(2, 1, oscs)

    @test collect(pp[pd] for pd in pd_fun(ts)) == repeat(pp_vals, 4)
    @test collect(scp1[pd] for pd in pd_fun(ts)) == repeat(scp1_vals, 2)
    @test collect(scp2[pd] for pd in pd_fun(ts)) == repeat(scp2_vals, 2)
    @test collect(sp1[pd] for pd in pd_fun(ts)) == sp1_vals(6)
    @test collect(sp2[pd] for pd in pd_fun(ts)) == sp2_vals(2)
    @test collect(sp3[pd] for pd in pd_fun(ts)) == sp3_vals(1)
    @test collect(sp4[pd] for pd in pd_fun(ts)) == sp4_vals(1)

    # Tests for a TwoLevel time structure with
    # representative periods
    ts = TwoLevel(2, 1, rps1)

    @test collect(pp[pd] for pd in pd_fun(ts)) == repeat(pp_vals, 4)
    @test collect(rp1[pd] for pd in pd_fun(ts)) == repeat(rp1_vals(3), 2)
    @test collect(rp2[pd] for pd in pd_fun(ts)) == repeat(rp2_vals(1), 2)
    @test collect(sp1[pd] for pd in pd_fun(ts)) == sp1_vals(6)
    @test collect(sp2[pd] for pd in pd_fun(ts)) == sp2_vals(2)
    @test collect(sp5[pd] for pd in pd_fun(ts)) == sp5_vals(3)
    @test collect(sp6[pd] for pd in pd_fun(ts)) == sp6_vals(1)

    # Tests for a TwoLevel time structure with
    # representative periods and operational scenarios
    ts = TwoLevel(2, 1, rps2)

    @test collect(pp[pd] for pd in pd_fun(ts)) == repeat(pp_vals, 8)
    @test collect(scp1[pd] for pd in pd_fun(ts)) == repeat(scp1_vals, 4)
    @test collect(scp2[pd] for pd in pd_fun(ts)) == repeat(scp2_vals, 4)
    @test collect(rp1[pd] for pd in pd_fun(ts)) == repeat(rp1_vals(6), 2)
    @test collect(rp2[pd] for pd in pd_fun(ts)) == repeat(rp2_vals(2), 2)
    @test collect(rp3[pd] for pd in pd_fun(ts)) == repeat(rp3_vals, 2)
    @test collect(rp4[pd] for pd in pd_fun(ts)) == repeat(rp4_vals, 2)
    @test collect(sp1[pd] for pd in pd_fun(ts)) == sp1_vals(12)
    @test collect(sp2[pd] for pd in pd_fun(ts)) == sp2_vals(4)
    @test collect(sp3[pd] for pd in pd_fun(ts)) == sp3_vals(2)
    @test collect(sp4[pd] for pd in pd_fun(ts)) == sp4_vals(2)
    @test collect(sp5[pd] for pd in pd_fun(ts)) == sp5_vals(6)
    @test collect(sp6[pd] for pd in pd_fun(ts)) == sp6_vals(2)
    @test collect(sp7[pd] for pd in pd_fun(ts)) == vcat(rp3_vals, rp3_vals .+ 1000)
    @test collect(sp8[pd] for pd in pd_fun(ts)) == vcat(rp4_vals, rp4_vals .+ 1000)

    # Tests for a TwoLevel tree time structure with
    # representative periods and operational scenarios
    ts = TwoLevelTree(1, [2], st)

    @test collect(pp[pd] for pd in pd_fun(ts)) == repeat(pp_vals, 3)
    @test collect(sn1[pd] for pd in pd_fun(ts)) == sn1_vals(3)
    @test collect(sn2[pd] for pd in pd_fun(ts)) == sn2_vals(1)
end

@testitem "Profile conversion" begin
    fp = FixedProfile(12)
    @test TimeStruct._internal_convert(Int64, fp) == FixedProfile(12)
    @test TimeStruct._internal_convert(Float64, fp) == FixedProfile(12.0)

    op_int = OperationalProfile([1, 2, 3])
    op_float = TimeStruct._internal_convert(Float64, op_int)
    @test typeof(op_float) == OperationalProfile{Float64}
    op_int = TimeStruct._internal_convert(Int64, op_int)
    @test TimeStruct.profilevaluetype(op_int) == Int64

    sp = ScenarioProfile([op_int, op_float])
    @test TimeStruct.profilevaluetype(sp) == Float64
    sp_int = TimeStruct._internal_convert(Int64, sp)
    @test TimeStruct.profilevaluetype(sp_int) == Int64
    sp_int = TimeStruct._internal_convert(Int64, sp_int)
    @test TimeStruct.profilevaluetype(sp_int) == Int64

    rp = RepresentativeProfile([sp, sp_int])
    @test TimeStruct.profilevaluetype(rp) == Float64
    rp_int = TimeStruct._internal_convert(Int64, rp)
    @test TimeStruct.profilevaluetype(rp_int) == Int64
    rp_int = TimeStruct._internal_convert(Int64, rp_int)
    @test TimeStruct.profilevaluetype(rp_int) == Int64

    stp = StrategicProfile([sp, rp, 2 * rp])
    @test TimeStruct.profilevaluetype(stp) == Float64
    stp_int = TimeStruct._internal_convert(Int64, stp)
    @test TimeStruct.profilevaluetype(stp_int) == Int64
    stp_int = TimeStruct._internal_convert(Int64, stp_int)
    @test TimeStruct.profilevaluetype(stp_int) == Int64

    ssp = StrategicStochasticProfile([[sp, rp], [2 * sp, 3 * rp]])
    @test TimeStruct.profilevaluetype(ssp) == Float64
    ssp_int = TimeStruct._internal_convert(Int64, ssp)
    @test TimeStruct.profilevaluetype(ssp_int) == Int64
    ssp_int = TimeStruct._internal_convert(Int64, ssp_int)
    @test TimeStruct.profilevaluetype(ssp_int) == Int64

    v = [FixedProfile(1.0)]
    push!(v, FixedProfile(2.0))
    push!(v, FixedProfile(3))
    @test typeof(v) == Vector{FixedProfile{Float64}}

    v = [OperationalProfile([1.0, 2.0, 3.0])]
    push!(v, OperationalProfile([4.0, 5.0]))
    push!(v, OperationalProfile([6, 7]))
    @test typeof(v) == Vector{OperationalProfile{Float64}}
end

@testitem "Profile printing" begin
    plain(p; limit = false) = sprint(show, MIME"text/plain"(), p; context = :limit => limit)

    fp = FixedProfile(3.0)
    @test repr(fp) == "FixedProfile(3.0)"
    @test plain(fp) == "FixedProfile with eltype Float64: [3.0]"
    @test sprint(show, fp; context = :compact => true) == "FixedProfile with eltype Float64"

    op = OperationalProfile(collect(1:12))
    @test repr(op) == "OperationalProfile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])"
    @test sprint(show, op; context = :limit => true) ==
          "OperationalProfile([1, 2, 3, 4, 5  …  8, 9, 10, 11, 12])"
    @test plain(op) ==
          "12-element OperationalProfile with eltype Int64: " *
          "[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]"
    @test plain(op; limit = true) ==
          "12-element OperationalProfile with eltype Int64: [1, 2, 3, 4, 5  …  8, 9, 10, 11, 12]"

    stp = StrategicProfile([OperationalProfile([1, 2]), FixedProfile(3)])
    @test repr(stp) == "StrategicProfile([OperationalProfile([1, 2]), FixedProfile(3)])"
    @test plain(stp) ==
          "2-element StrategicProfile with eltype Int64:\n" *
          "[\n  2-element OperationalProfile[1, 2]\n  FixedProfile[3]\n]"
    @test !occursin('\n', string(stp))

    stp = StrategicProfile(collect(1:12))
    @test count(==('\n'), plain(stp)) == 14
    @test plain(stp; limit = true) ==
          "12-element StrategicProfile with eltype Int64:\n[\n  FixedProfile[1]\n" *
          "  FixedProfile[2]\n  ⋮\n  FixedProfile[11]\n  FixedProfile[12]\n]"

    # Small values are not rounded away, and short and long profiles print alike
    @test plain(OperationalProfile([0.1 + 0.2, 1 / 3])) ==
          "2-element OperationalProfile with eltype Float64: [0.3, 0.333333]"
    @test plain(OperationalProfile(collect(1:11) .* 1e-7); limit = true) ==
          "11-element OperationalProfile with eltype Float64: " *
          "[1.0e-7, 2.0e-7, 3.0e-7, 4.0e-7, 5.0e-7  …  7.0e-7, 8.0e-7, 9.0e-7, 1.0e-6, 1.1e-6]"
    @test plain(FixedProfile(1 / 3)) == "FixedProfile with eltype Float64: [0.333333]"

    # No vertical ellipsis unless elements are hidden
    nested(n) = StrategicProfile([RepresentativeProfile([1, 2]) for _ in 1:n])
    @test !occursin('⋮', plain(nested(4); limit = true))
    @test occursin('⋮', plain(nested(5); limit = true))
    stp = StrategicProfile([
        RepresentativeProfile([ScenarioProfile([1, 2]) for _ in 1:2]) for _ in 1:3
    ])
    @test !occursin('⋮', plain(stp; limit = true))

    ssp = StrategicStochasticProfile([[1, 2], [3]])
    @test repr(ssp) ==
          "StrategicStochasticProfile([[FixedProfile(1), FixedProfile(2)], [FixedProfile(3)]])"
    @test plain(ssp) ==
          "2-element StrategicStochasticProfile with eltype Int64:\n[\n" *
          "  2-element Vector\n  [\n    FixedProfile[1]\n    FixedProfile[2]\n  ]\n" *
          "  1-element Vector\n  [\n    FixedProfile[3]\n  ]\n]"

    pp = PartitionProfile([1, 2])
    @test repr(pp) == "PartitionProfile([1, 2])"
    @test plain(pp) == "2-element PartitionProfile with eltype Int64: [1, 2]"
    stp = StrategicProfile([pp, FixedProfile(3)])
    @test plain(stp) ==
          "2-element StrategicProfile with eltype Int64:\n" *
          "[\n  2-element PartitionProfile[1, 2]\n  FixedProfile[3]\n]"
end

@testitem "Profile and unary operators" begin
    # FixedProfile
    profile = +FixedProfile(10)
    @test profile.val == 10

    profile = -FixedProfile(10)
    @test profile.val == -10

    # OperationalProfile
    profile = +OperationalProfile([1, 2, 3])
    @test profile.vals == [1, 2, 3]

    profile = -OperationalProfile([1, 2, 3])
    @test profile.vals == [-1, -2, -3]

    # PartitionProfile
    profile = +PartitionProfile([1, 2, 3])
    @test profile.vals == [1, 2, 3]

    profile = -PartitionProfile([1, 2, 3])
    @test profile.vals == [-1, -2, -3]

    # StrategicProfile
    simple = SimpleTimes(10, 1)
    ts = TwoLevel(3, 5, simple)

    profile = +StrategicProfile([1, 2, 3])
    vals = collect(profile[sp] for sp in strat_periods(ts))
    @test vals == [1, 2, 3]

    profile = -StrategicProfile([1, 2, 3])
    vals = collect(profile[sp] for sp in strat_periods(ts))
    @test vals == [-1, -2, -3]

    # ScenarioProfile
    oscen = OperationalScenarios([SimpleTimes(5, 1), SimpleTimes(5, 1)])
    rpers = RepresentativePeriods(2, 5, [0.6, 0.4], [oscen, oscen])
    ts = TwoLevel(3, 5, rpers)
    profile = +ScenarioProfile([1, 2, 3])
    vals = collect(profile[sc] for sc in opscenarios(ts))
    @test vals == [1, 2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2]

    profile = -ScenarioProfile([1, 2, 3])
    vals = collect(profile[sc] for sc in opscenarios(ts))
    @test vals == [-1, -2, -1, -2, -1, -2, -1, -2, -1, -2, -1, -2]

    # RepresentativeProfile
    rpers = RepresentativePeriods(2, 5, [0.6, 0.4], [SimpleTimes(5, 1), SimpleTimes(5, 1)])
    ts = TwoLevel(3, 5, rpers)

    profile = +RepresentativeProfile([1, 2, 3])
    vals = collect(profile[rp] for rp in repr_periods(ts))
    @test vals == [1, 2, 1, 2, 1, 2]

    profile = -RepresentativeProfile([1, 2, 3])
    vals = collect(profile[rp] for rp in repr_periods(ts))
    @test vals == [-1, -2, -1, -2, -1, -2]

    # StrategicStochasticProfile
    tree = TwoLevelTree(5, [3, 2], SimpleTimes(5, 1))
    ssp_unary = StrategicStochasticProfile([[1], [2, 3, 4], [5, 6, 7, 8, 9, 10]])

    profile = +ssp_unary
    @test all(profile[n] == ssp_unary[n] for n in strat_nodes(tree))

    profile = -ssp_unary
    @test all(profile[n] == -ssp_unary[n] for n in strat_nodes(tree))
end

@testitem "Profile addition and subtraction" begin
    day = SimpleTimes(5, 1)
    ts_strat = TwoLevel(3, 10, SimpleTimes(5, 1))
    ts_part = partition_duration(ts_strat, 2)
    ts_scen = TwoLevel(2, 10, OperationalScenarios(3, SimpleTimes(5, 1)))
    ts_repr = TwoLevel(
        2,
        5,
        RepresentativePeriods(2, 5, [0.5, 0.5], [SimpleTimes(5, 1), SimpleTimes(5, 1)]),
    )
    ts_repr_part = partition_duration(ts_repr, 2)
    ts_scen_part = partition_duration(ts_scen, 2)

    fp = FixedProfile(3)
    fp2 = FixedProfile(10)
    op = OperationalProfile([1, 2, 3, 4, 5])
    op2 = OperationalProfile([6, 7, 8, 9, 10])
    pp = PartitionProfile([1, 2, 3])
    pp2 = PartitionProfile([6, 7, 8])
    sp = StrategicProfile([
        OperationalProfile([1, 2, 3, 4, 5]),
        OperationalProfile([6, 7, 8, 9, 10]),
        FixedProfile(2),
    ])
    sp2 = StrategicProfile([FixedProfile(1), FixedProfile(2), FixedProfile(3)])
    scp = ScenarioProfile([
        OperationalProfile([1, 2, 3, 4, 5]),
        OperationalProfile([6, 7, 8, 9, 10]),
        FixedProfile(2),
    ])
    scp2 = ScenarioProfile([FixedProfile(1), FixedProfile(2), FixedProfile(3)])
    rp = RepresentativeProfile([
        OperationalProfile([1, 2, 3, 4, 5]),
        OperationalProfile([6, 7, 8, 9, 10]),
    ])
    rp2 = RepresentativeProfile([FixedProfile(1), FixedProfile(2)])

    # FixedProfile + FixedProfile
    @test all((fp+fp2)[t] == fp[t] + fp2[t] for t in day)
    @test all((fp+fp2)[t] == (fp2+fp)[t] for t in day)

    # OperationalProfile + OperationalProfile
    @test all((op+op2)[t] == op[t] + op2[t] for t in day)
    @test all((op+op2)[t] == (op2+op)[t] for t in day)

    # FixedProfile + OperationalProfile
    @test all((fp+op)[t] == fp[t] + op[t] for t in day)
    @test all((fp+op)[t] == (op+fp)[t] for t in day)

    # PartitionProfile + PartitionProfile
    @test all((pp+pp2)[t] == pp[t] + pp2[t] for t in ts_part)
    @test all((pp+pp2)[t] == (pp2+pp)[t] for t in ts_part)

    # FixedProfile + PartitionProfile
    @test all((fp+pp)[t] == fp[t] + pp[t] for t in ts_part)
    @test all((fp+pp)[t] == (pp+fp)[t] for t in ts_part)

    # StrategicProfile + StrategicProfile
    @test all((sp+sp2)[t] == sp[t] + sp2[t] for t in ts_strat)
    @test all((sp+sp2)[t] == (sp2+sp)[t] for t in ts_strat)

    # StrategicProfile + OperationalProfile
    @test all((sp+op)[t] == sp[t] + op[t] for t in ts_strat)
    @test all((sp+op)[t] == (op+sp)[t] for t in ts_strat)

    # StrategicProfile + PartitionProfile
    @test all((sp2+pp)[t] == sp2[t] + pp[t] for t in ts_part)
    @test all((sp2+pp)[t] == (pp+sp2)[t] for t in ts_part)

    # FixedProfile + StrategicProfile
    @test all((fp+sp)[t] == fp[t] + sp[t] for t in ts_strat)
    @test all((fp+sp)[t] == (sp+fp)[t] for t in ts_strat)

    # ScenarioProfile + ScenarioProfile
    @test all((scp+scp2)[t] == scp[t] + scp2[t] for t in ts_scen)
    @test all((scp+scp2)[t] == (scp2+scp)[t] for t in ts_scen)

    # ScenarioProfile + OperationalProfile
    @test all((scp+op)[t] == scp[t] + op[t] for t in ts_scen)
    @test all((scp+op)[t] == (op+scp)[t] for t in ts_scen)

    # ScenarioProfile + OperationalProfile
    @test all((scp2+pp)[t] == scp2[t] + pp[t] for t in ts_scen_part)
    @test all((scp2+pp)[t] == (pp+scp2)[t] for t in ts_scen_part)

    # FixedProfile + ScenarioProfile
    @test all((fp+scp)[t] == fp[t] + scp[t] for t in ts_scen)
    @test all((fp+scp)[t] == (scp+fp)[t] for t in ts_scen)

    # RepresentativeProfile + RepresentativeProfile
    @test all((rp+rp2)[t] == rp[t] + rp2[t] for t in ts_repr)
    @test all((rp+rp2)[t] == (rp2+rp)[t] for t in ts_repr)

    # RepresentativeProfile + OperationalProfile
    @test all((rp+op)[t] == rp[t] + op[t] for t in ts_repr)
    @test all((rp+op)[t] == (op+rp)[t] for t in ts_repr)

    # RepresentativeProfile + PartitionProfile
    @test all((rp2+pp)[t] == rp2[t] + pp[t] for t in ts_repr_part)
    @test all((rp2+pp)[t] == (pp+rp2)[t] for t in ts_repr_part)

    # FixedProfile + RepresentativeProfile
    @test all((fp+rp)[t] == fp[t] + rp[t] for t in ts_repr)
    @test all((fp+rp)[t] == (rp+fp)[t] for t in ts_repr)

    # Subtraction: a - b = a + (-b), spot-check across profile type pairs
    @test all((fp-fp2)[t] == fp[t] - fp2[t] for t in day)
    @test all((op-fp)[t] == op[t] - fp[t] for t in day)
    @test all((fp-op)[t] == fp[t] - op[t] for t in day)
    @test all((sp-op)[t] == sp[t] - op[t] for t in ts_strat)
    @test all((fp-sp)[t] == fp[t] - sp[t] for t in ts_strat)
    @test all((scp-op)[t] == scp[t] - op[t] for t in ts_scen)
    @test all((fp-scp)[t] == fp[t] - scp[t] for t in ts_scen)
    @test all((rp-op)[t] == rp[t] - op[t] for t in ts_repr)
    @test all((fp-rp)[t] == fp[t] - rp[t] for t in ts_repr)

    # StrategicStochasticProfile setup
    tree = TwoLevelTree(5, [3, 2], SimpleTimes(5, 1))
    tree_part = partition_duration(tree, 2)
    ssp = StrategicStochasticProfile([
        [OperationalProfile([1, 2, 3, 4, 5])],
        [
            OperationalProfile([2, 3, 4, 5, 6]),
            OperationalProfile([3, 4, 5, 6, 7]),
            OperationalProfile([4, 5, 6, 7, 8]),
        ],
        [
            OperationalProfile([5, 6, 7, 8, 9]),
            OperationalProfile([6, 7, 8, 9, 10]),
            OperationalProfile([7, 8, 9, 10, 11]),
            OperationalProfile([8, 9, 10, 11, 12]),
            OperationalProfile([9, 10, 11, 12, 13]),
            OperationalProfile([10, 11, 12, 13, 14]),
        ],
    ])
    ssp2 = StrategicStochasticProfile([
        [FixedProfile(1)],
        [FixedProfile(2), FixedProfile(3), FixedProfile(4)],
        [
            FixedProfile(5),
            FixedProfile(6),
            FixedProfile(7),
            FixedProfile(8),
            FixedProfile(9),
            FixedProfile(10),
        ],
    ])

    # StrategicStochasticProfile + Number
    @test all((ssp+10)[t] == ssp[t] + 10 for t in tree)
    @test all((10+ssp)[t] == ssp[t] + 10 for t in tree)

    # StrategicStochasticProfile - Number
    @test all((ssp-1)[t] == ssp[t] - 1 for t in tree)

    # StrategicStochasticProfile * Number
    @test all((ssp*2)[t] == ssp[t] * 2 for t in tree)
    @test all((2*ssp)[t] == ssp[t] * 2 for t in tree)

    # StrategicStochasticProfile / Number
    @test all((ssp/2)[t] == ssp[t] / 2 for t in tree)

    # StrategicStochasticProfile + StrategicStochasticProfile
    @test all((ssp+ssp2)[t] == ssp[t] + ssp2[t] for t in tree)
    @test all((ssp+ssp2)[t] == (ssp2+ssp)[t] for t in tree)

    # StrategicStochasticProfile + OperationalProfile
    @test all((ssp+op)[t] == ssp[t] + op[t] for t in tree)
    @test all((ssp+op)[t] == (op+ssp)[t] for t in tree)

    # StrategicStochasticProfile + PartitionProfile
    @test all((ssp2+pp)[t] == ssp2[t] + pp[t] for t in tree_part)
    @test all((ssp2+pp)[t] == (pp+ssp2)[t] for t in tree_part)

    # FixedProfile + StrategicStochasticProfile
    @test all((fp+ssp)[t] == fp[t] + ssp[t] for t in tree)
    @test all((fp+ssp)[t] == (ssp+fp)[t] for t in tree)

    # StrategicStochasticProfile subtraction (via unary -)
    @test all((ssp-ssp2)[t] == ssp[t] - ssp2[t] for t in tree)
    @test all((ssp-op)[t] == ssp[t] - op[t] for t in tree)
    @test all((fp-ssp)[t] == fp[t] - ssp[t] for t in tree)
end

@testitem "Iteration utilities" begin
    using Dates

    uniform_day = SimpleTimes(24, 1)
    uniform_week = TwoLevel(7, 24, uniform_day)
    uw_col = collect(uniform_week)

    for (k, t) in enumerate(withprev(uniform_week))
        @test length(t) == 2
        @test t[1] == (TimeStruct.isfirst(t[2]) ? nothing : uw_col[k-1])
        @test t[2] == uw_col[k]
    end

    for (k, t) in enumerate(withnext(uniform_week))
        @test length(t) == 2
        @test t[1] == uw_col[k]
        if k < length(uw_col)
            @test t[2] == (TimeStruct.isfirst(uw_col[k+1]) ? nothing : uw_col[k+1])
        else
            @test t[2] === nothing
        end
    end

    two_level_tree = TwoLevelTree(5, [3, 2], uniform_day)
    for (prev, n) in withprev(strat_periods(two_level_tree))
        @test n.parent == prev
    end

    strat_scen_1 = first(strategic_scenarios(two_level_tree))
    for (prev, n) in withprev(strat_periods(strat_scen_1))
        @test n.parent == prev
    end

    @test_throws ErrorException withnext(strat_periods(two_level_tree))
    @test_throws ErrorException chunk(strat_periods(two_level_tree), 2)
    @test_throws ErrorException chunk_duration(strat_periods(two_level_tree), 2)
    @test_throws ErrorException chunk(strat_periods(two_level_tree), 2; cyclic = true)
    @test_throws ErrorException chunk_duration(
        strat_periods(two_level_tree),
        2;
        cyclic = true,
    )

    periods = SimpleTimes(10, 1)

    per_next = collect(collect(ts) for ts in chunk(periods, 5))
    @test length(per_next[1]) == 5
    @test length(per_next[7]) == 4
    @test length(per_next[10]) == 1
    @test per_next[1] == collect(Iterators.take(periods, 5))

    per_prev = collect(collect(ts) for ts in chunk(Iterators.reverse(periods), 5))
    @test length(per_prev[1]) == 5
    @test length(per_next[7]) == 4
    @test length(per_next[10]) == 1
    @test per_prev[10] == [first(periods)]

    per_cyclic = collect(collect(ts) for ts in chunk(periods, 5; cyclic = true))
    for pc in per_cyclic
        @test length(pc) == 5
    end

    periods = SimpleTimes([1, 1, 2, 2, 3, 1, 3])
    pers = [t for t in TimeStruct.take_duration(periods, 5)]
    @test sum(duration(t) for t in pers) >= 5

    sdur = collect(collect(ts) for ts in chunk_duration(periods, 5))
    for s in sdur
        @test (sum(duration(t) for t in s) >= 5) || (last(periods) in s)
    end
    @test length(collect(chunk_duration(periods, 5))) == length(periods)
    @test Base.IteratorEltype(chunk_duration(periods, 5)) == Base.EltypeUnknown()

    # The wrappers have the size of the wrapped iterator
    filtered = Iterators.filter(t -> duration(t) > 1, periods)
    pers_vec = collect(periods)
    for w in [withprev, withnext, x -> chunk(x, 2), x -> chunk_duration(x, 2)]
        @test Base.IteratorSize(w(filtered)) == Base.SizeUnknown()
        @test length(collect(w(filtered))) == count(_ -> true, filtered)
        @test Base.IteratorSize(w(pers_vec)) == Base.HasShape{1}()
        @test size(collect(w(pers_vec))) == size(pers_vec)
        @test Base.IteratorSize(w(periods)) == Base.HasLength()
    end
    @test [t for (_, t) in collect(withprev(filtered))] == collect(filtered)
    @test [t for (t, _) in collect(withnext(filtered))] == collect(filtered)

    # `withprev` and `withnext` over partitions restart in each strategic period
    ts_parts = TwoLevel(2, 24, SimpleTimes(6, 1))
    parts = partition_duration(ts_parts, 2)
    @test [isfirst(p) for p in parts] == [true, false, false, true, false, false]
    p = collect(parts)
    @test [t for (_, t) in withprev(parts)] == p
    prevs = [prev for (prev, _) in withprev(parts)]
    @test prevs == [nothing, p[1], p[2], nothing, p[4], p[5]]
    nexts = [next for (_, next) in withnext(parts)]
    @test nexts == [p[2], p[3], nothing, p[5], p[6], nothing]
    sp_parts = partition_duration(first(strat_periods(ts_parts)), 2)
    @test length(collect(withprev(sp_parts))) == 3

    # Iterators with tuples as state
    rep_day = RepresentativePeriods(2, 24, [0.5, 0.5], [uniform_day, uniform_day])
    sp_rep = first(strat_periods(TwoLevel(2, 24, rep_day)))
    for ts in [uniform_week, sp_rep], cyclic in [false, true]
        chunks = collect(collect(c) for c in chunk_duration(ts, 5; cyclic))
        @test length(chunks) == length(ts)
        @test all(first(c) == t for (c, t) in zip(chunks, ts))
        @test all(sum(duration(t) for t in c) >= 5 for c in chunks[1:(end-5)])
    end

    @testset "Partitions" begin
        ts_ops = SimpleTimes([1, 2, 3, 6, 1, 1, 1, 1, 1, 1])

        # Test of the duration partitions when using operational scenarios
        @testset "Partitions - OperationalScenarios" begin
            ts = OperationalScenarios(2, ts_ops)
            ops = collect(ts)

            osc = first(opscenarios(ts))
            pds_osc = [pd for pd in partition_duration(osc, 6)]
            idx = [1:3, 4:4, 5:10]

            @test typeof(pds_osc[1]) <: TimeStruct.OpScenPart{3,<:TimeStruct.ScenarioPeriod}
            @test all(collect(pds_osc[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_osc[1]) == first(ops)
            @test last(pds_osc[1]) == ops[3]
            @test length(pds_osc[1]) == 3
            @test repr(pds_osc[3]) == "sc1-part3"

            @test length(pds_osc) == 3
            @test isa(
                partition_duration(osc, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.OperationalScenario{Int,SimpleTimes{Int}},
                    Int,
                    FixedProfile{Int},
                },
            )

            @test eltype(partition_duration(osc, 6)) == TimeStruct.OpScenPart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_osc)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            @test length(pds_tl) == 6
            @test all(pds_osc[k] == pds_tl[k] for k in 1:3)
        end

        # Test of the duration partitions when using representative periods
        @testset "Partitions - RepresentativePeriods" begin
            ts = RepresentativePeriods(2, 1, ts_ops)
            ops = collect(ts)

            rp = first(repr_periods(ts))
            pds_rp = [pd for pd in partition_duration(rp, 6)]
            idx = [1:3, 4:4, 5:10]

            @test typeof(pds_rp[1]) <: TimeStruct.ReprPart{3,<:TimeStruct.ReprPeriod}
            @test all(collect(pds_rp[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_rp[1]) == first(ops)
            @test last(pds_rp[1]) == ops[3]
            @test length(pds_rp[1]) == 3
            @test repr(pds_rp[3]) == "rp1-part3"

            @test length(pds_rp) == 3
            @test isa(
                partition_duration(rp, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.RepresentativePeriod{Int,SimpleTimes{Int}},
                    Int,
                    FixedProfile{Int},
                },
            )
            @test eltype(partition_duration(rp, 6)) == TimeStruct.ReprPart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_rp)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            @test length(pds_tl) == 6
            @test all(pds_rp[k] == pds_tl[k] for k in 1:3)
        end

        # Test of the duration partitions when using representative periods
        # with operational scenarios
        @testset "Partitions - RepresentativePeriods{OperationalScenarios}" begin
            oscs = OperationalScenarios(2, ts_ops)
            ts = RepresentativePeriods(2, 1, oscs)
            ops = collect(ts)

            rp = first(repr_periods(ts))
            osc = first(opscenarios(rp))
            pds_osc = [pd for pd in partition_duration(osc, 6)]
            idx = [1:3, 4:4, 5:10]

            @test typeof(pds_osc[1]) <: TimeStruct.ReprOpScenPart{3,<:TimeStruct.ReprPeriod}
            @test all(collect(pds_osc[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_osc[1]) == first(ops)
            @test last(pds_osc[1]) == ops[3]
            @test length(pds_osc[1]) == 3
            @test repr(pds_osc[3]) == "rp1-sc1-part3"

            @test length(pds_osc) == 3
            @test isa(
                partition_duration(osc, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.ReprOpScenario{
                        Int,
                        TimeStruct.OperationalScenario{Int,SimpleTimes{Int}},
                    },
                    Int,
                    FixedProfile{Int},
                },
            )
            @test eltype(partition_duration(osc, 6)) == TimeStruct.ReprOpScenPart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_osc)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            pds_rp = [pd for pd in partition_duration(rp, 6)]
            @test length(pds_tl) == 12
            @test all(pds_rp[k] == pds_tl[k] for k in 1:3)
            @test all(pds_osc[k] == pds_tl[k] for k in 1:3)
        end

        # Test of the duration partitions when using strategic periods
        @testset "Partitions - TwoLevel" begin
            ts = TwoLevel(2, 1, ts_ops)
            ops = collect(ts)

            sp = first(strategic_periods(ts))
            pds_sp = [pd for pd in partition_duration(sp, 6)]
            idx = [1:3, 4:4, 5:10]

            @test typeof(pds_sp[1]) <:
                  TimeStruct.StratPart{3,<:TimeStruct.OperationalPeriod}
            @test all(collect(pds_sp[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_sp[1]) == first(ops)
            @test last(pds_sp[1]) == ops[3]
            @test length(pds_sp[1]) == 3
            @test repr(pds_sp[3]) == "sp1-part3"

            @test length(pds_sp) == 3
            @test isa(
                partition_duration(sp, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.StrategicPeriod{Int,Int,SimpleTimes{Int}},
                    Int,
                    FixedProfile{Int},
                },
            )
            @test eltype(partition_duration(sp, 6)) == TimeStruct.StratPart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_sp)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            @test length(pds_tl) == 6
            @test all(pds_sp[k] == pds_tl[k] for k in 1:3)
        end

        # Test of the duration partitions when using strategic periods with
        # operational scenarios
        @testset "Partitions - TwoLevel{OperationalScenarios}" begin
            oscs = OperationalScenarios(2, ts_ops)
            ts = TwoLevel(2, 1, oscs)
            ops = collect(ts)

            sp = first(strategic_periods(ts))
            osc = first(opscenarios(sp))
            pds_osc = [pd for pd in partition_duration(osc, 6)]
            idx = [1:3, 4:4, 5:10]

            @test typeof(pds_osc[1]) <:
                  TimeStruct.StratOpScenPart{3,<:TimeStruct.OperationalPeriod}
            @test all(collect(pds_osc[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_osc[1]) == first(ops)
            @test last(pds_osc[1]) == ops[3]
            @test length(pds_osc[1]) == 3
            @test repr(pds_osc[3]) == "sp1-sc1-part3"

            @test length(pds_osc) == 3
            @test isa(
                partition_duration(osc, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.StratOpScenario{
                        Int,
                        TimeStruct.OperationalScenario{Int,SimpleTimes{Int}},
                    },
                    Int,
                    FixedProfile{Int},
                },
            )
            @test eltype(partition_duration(osc, 6)) == TimeStruct.StratOpScenPart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_osc)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            pds_sp = [pd for pd in partition_duration(sp, 6)]
            @test length(pds_tl) == 12
            @test length(pds_sp) == 6
            @test all(pds_sp[k] == pds_tl[k] for k in 1:3)
            @test all(pds_osc[k] == pds_tl[k] for k in 1:3)
        end

        # Test of the duration partitions when using strategic periods with
        # representative periods
        @testset "Partitions - TwoLevel{RepresentativePeriods}" begin
            rps = RepresentativePeriods(2, 1, ts_ops)
            ts = TwoLevel(2, 1, rps)
            ops = collect(ts)

            sp = first(strategic_periods(ts))
            rp = first(repr_periods(sp))
            pds_rp = [pd for pd in partition_duration(rp, 6)]
            idx = [1:3, 4:4, 5:10]

            @test typeof(pds_rp[1]) <:
                  TimeStruct.StratReprPart{3,<:TimeStruct.OperationalPeriod}
            @test all(collect(pds_rp[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_rp[1]) == first(ops)
            @test last(pds_rp[1]) == ops[3]
            @test length(pds_rp[1]) == 3
            @test repr(pds_rp[3]) == "sp1-rp1-part3"

            @test length(pds_rp) == 3
            @test isa(
                partition_duration(rp, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.StratReprPeriod{
                        Int,
                        TimeStruct.RepresentativePeriod{Int,SimpleTimes{Int}},
                    },
                    Int,
                    FixedProfile{Int},
                },
            )
            @test eltype(partition_duration(rp, 6)) == TimeStruct.StratReprPart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_rp)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            pds_sp = [pd for pd in partition_duration(sp, 6)]
            @test length(pds_tl) == 12
            @test length(pds_sp) == 6
            @test all(pds_sp[k] == pds_tl[k] for k in 1:3)
            @test all(pds_rp[k] == pds_tl[k] for k in 1:3)
        end

        # Test of the duration partitions when using strategic periods with
        # operational scenarios and representative periods
        @testset "Partitions - TwoLevel{RepresentativePeriods{OperationalScenarios}}" begin
            oscs = OperationalScenarios(2, ts_ops)
            rps = RepresentativePeriods(2, 1, oscs)
            ts = TwoLevel(2, 1, rps)
            ops = collect(ts)

            sp = first(strategic_periods(ts))
            rp = first(repr_periods(sp))
            osc = first(opscenarios(rp))
            pds_osc = [pd for pd in partition_duration(osc, 6)]
            idx = [1:3, 4:4, 5:10]

            @test typeof(pds_osc[1]) <:
                  TimeStruct.StratReprOpScenPart{3,<:TimeStruct.OperationalPeriod}
            @test all(collect(pds_osc[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_osc[1]) == first(ops)
            @test last(pds_osc[1]) == ops[3]
            @test length(pds_osc[1]) == 3
            @test repr(pds_osc[3]) == "sp1-rp1-sc1-part3"

            @test length(pds_osc) == 3
            @test isa(
                partition_duration(osc, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.StratReprOpScenario{
                        Int,
                        TimeStruct.OperationalScenario{Int,SimpleTimes{Int}},
                    },
                    Int,
                    FixedProfile{Int},
                },
            )
            @test eltype(partition_duration(osc, 6)) == TimeStruct.StratReprOpScenPart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_osc)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            pds_sp = [pd for pd in partition_duration(sp, 6)]
            pds_rp = [pd for pd in partition_duration(rp, 6)]
            @test length(pds_tl) == 24
            @test length(pds_sp) == 12
            @test length(pds_rp) == 6
            @test all(pds_sp[k] == pds_tl[k] for k in 1:3)
            @test all(pds_rp[k] == pds_tl[k] for k in 1:3)
            @test all(pds_osc[k] == pds_tl[k] for k in 1:3)
        end

        # Test of the duration partitions when using strategic periods and a vector of durations
        @testset "Partitions - TwoLevel w Vector" begin
            ts = TwoLevel(2, 1, ts_ops)
            ops = collect(ts)

            sp = first(strategic_periods(ts))
            dur = [3, 9, 6]
            pds_sp = [pd for pd in partition_duration(sp, dur)]
            idx = [1:2, 3:4, 5:10]

            @test typeof(pds_sp[1]) <:
                  TimeStruct.StratPart{2,<:TimeStruct.OperationalPeriod}
            @test all(collect(pds_sp[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_sp[1]) == first(ops)
            @test last(pds_sp[1]) == ops[2]
            @test length(pds_sp[1]) == 2
            @test repr(pds_sp[3]) == "sp1-part3"

            @test length(pds_sp) == 3
            @test isa(
                partition_duration(sp, dur),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.StrategicPeriod{Int,Int,SimpleTimes{Int}},
                    Int,
                    PartitionProfile{Int},
                },
            )
            @test eltype(partition_duration(sp, dur)) == TimeStruct.StratPart
            @test all(
                sum(duration(t) for t in pd) >= dur[k] for (k, pd) in enumerate(pds_sp)
            )

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, dur)
            @test length(pds_tl) == 6
            @test all(pds_sp[k] == pds_tl[k] for k in 1:3)
        end

        # Test of the duration partitions when using strategic periods and a time profile of
        # durations
        @testset "Partitions - TwoLevel w TimeProfile" begin
            ts = TwoLevel(2, 1, ts_ops)
            sp = first(strategic_periods(ts))
            ops = collect(ts)

            dur = StrategicProfile([FixedProfile(6), PartitionProfile([3, 9, 3, 3])])
            pds_ts = partition_duration(ts, dur)
            idx = [1:3, 4:4, 5:10, 11:12, 13:14, 15:17, 18:20]

            @test typeof(pds_ts[1]) <:
                  TimeStruct.StratPart{3,<:TimeStruct.OperationalPeriod}
            @test typeof(pds_ts[2]) <:
                  TimeStruct.StratPart{1,<:TimeStruct.OperationalPeriod}
            @test typeof(pds_ts[4]) <:
                  TimeStruct.StratPart{2,<:TimeStruct.OperationalPeriod}
            @test typeof(pds_ts[5]) <:
                  TimeStruct.StratPart{2,<:TimeStruct.OperationalPeriod}
            @test all(collect(pds_ts[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_ts[1]) == first(ops)
            @test last(pds_ts[1]) == ops[3]
            @test length(pds_ts[1]) == 3
            @test repr(pds_ts[3]) == "sp1-part3"

            @test length(pds_ts) == 7
            @test isa(
                partition_duration(sp, dur),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.StrategicPeriod{Int,Int,SimpleTimes{Int}},
                    Int,
                    StrategicProfile{Int,TimeProfile{Int}},
                },
            )
            @test eltype(partition_duration(sp, dur)) == TimeStruct.StratPart
            @test all(sum(duration(t) for t in pd) >= dur[pd] for pd in pds_ts)

            # Test of the iterator invariants
            pds_sp = [pd for pd in partition_duration(sp, dur)]
            @test length(pds_sp) == 3
            @test all(pds_sp[k] == pds_ts[k] for k in 1:3)
        end

        # Test of the duration partitions when using strategic nodes
        @testset "Partitions - TwoLevelTree" begin
            ts = TwoLevelTree(1, [2], ts_ops)
            ops = collect(ts)

            sp = strategic_periods(ts)[2]
            pds_sp = [pd for pd in partition_duration(sp, 6)]
            idx = [11:13, 14:14, 15:20]

            @test typeof(pds_sp[1]) <: TimeStruct.StratNodePart{3,<:TimeStruct.TreePeriod}
            @test all(collect(pds_sp[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_sp[1]) == ops[11]
            @test last(pds_sp[1]) == ops[13]
            @test length(pds_sp[1]) == 3
            @test repr(pds_sp[3]) == "sp2-br1-part3"

            @test length(pds_sp) == 3
            @test isa(
                partition_duration(sp, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.StratNode{Int,Int,SimpleTimes{Int}},
                    Int,
                    FixedProfile{Int},
                },
            )
            @test eltype(partition_duration(sp, 6)) == TimeStruct.StratNodePart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_sp)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            @test length(pds_tl) == 9
            @test all(pds_sp[k] == pds_tl[k+3] for k in 1:3)
        end

        # Test of the duration partitions when using strategic nodes with
        # operational scenarios
        @testset "Partitions - TwoLevelTree{OperationalScenarios}" begin
            oscs = OperationalScenarios(2, ts_ops)
            ts = TwoLevelTree(1, [2], oscs)
            ops = collect(ts)

            sp = strategic_periods(ts)[2]
            osc = first(opscenarios(sp))
            pds_osc = [pd for pd in partition_duration(osc, 6)]
            idx = [21:23, 24:24, 25:30]

            @test typeof(pds_osc[1]) <:
                  TimeStruct.StratNodeOpScenPart{3,<:TimeStruct.TreePeriod}
            @test all(collect(pds_osc[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_osc[1]) == ops[21]
            @test last(pds_osc[1]) == ops[23]
            @test length(pds_osc[1]) == 3
            @test repr(pds_osc[3]) == "sp2-br1-sc1-part3"

            @test length(pds_osc) == 3
            @test isa(
                partition_duration(osc, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.StratNodeOpScenario{
                        Int,
                        TimeStruct.OperationalScenario{Int,SimpleTimes{Int}},
                    },
                    Int,
                    FixedProfile{Int},
                },
            )
            @test eltype(partition_duration(osc, 6)) == TimeStruct.StratNodeOpScenPart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_osc)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            pds_sp = [pd for pd in partition_duration(sp, 6)]
            @test length(pds_tl) == 18
            @test length(pds_sp) == 6
            @test all(pds_sp[k] == pds_tl[k+6] for k in 1:3)
            @test all(pds_osc[k] == pds_tl[k+6] for k in 1:3)
        end

        # Test of the duration partitions when using strategic nodes with
        # representative periods
        @testset "Partitions - TwoLevelTree{RepresentativePeriods}" begin
            rps = RepresentativePeriods(2, 1, ts_ops)
            ts = TwoLevelTree(1, [2], rps)
            ops = collect(ts)

            sp = strategic_periods(ts)[2]
            rp = first(repr_periods(sp))
            pds_rp = [pd for pd in partition_duration(rp, 6)]
            idx = [21:23, 24:24, 25:30]

            @test typeof(pds_rp[1]) <:
                  TimeStruct.StratNodeReprPart{3,<:TimeStruct.TreePeriod}
            @test all(collect(pds_rp[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_rp[1]) == ops[21]
            @test last(pds_rp[1]) == ops[23]
            @test length(pds_rp[1]) == 3
            @test repr(pds_rp[3]) == "sp2-br1-rp1-part3"

            @test length(pds_rp) == 3
            @test isa(
                partition_duration(rp, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.StratNodeReprPeriod{
                        Int,
                        TimeStruct.RepresentativePeriod{Int,SimpleTimes{Int}},
                    },
                    Int,
                    FixedProfile{Int},
                },
            )
            @test eltype(partition_duration(rp, 6)) == TimeStruct.StratNodeReprPart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_rp)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            pds_sp = [pd for pd in partition_duration(sp, 6)]
            @test length(pds_tl) == 18
            @test length(pds_sp) == 6
            @test all(pds_sp[k] == pds_tl[k+6] for k in 1:3)
            @test all(pds_rp[k] == pds_tl[k+6] for k in 1:3)
        end

        # Test of the duration partitions when using strategic nodes with
        # operational scenarios and representative periods
        @testset "Partitions - TwoLevel{RepresentativePeriods{OperationalScenarios}}" begin
            oscs = OperationalScenarios(2, ts_ops)
            rps = RepresentativePeriods(2, 1, oscs)
            ts = TwoLevelTree(1, [2], rps)
            ops = collect(ts)

            sp = strategic_periods(ts)[2]
            rp = first(repr_periods(sp))
            osc = first(opscenarios(rp))
            pds_osc = [pd for pd in partition_duration(osc, 6)]
            idx = [41:43, 44:44, 45:50]

            @test typeof(pds_osc[1]) <:
                  TimeStruct.StratNodeReprOpScenPart{3,<:TimeStruct.TreePeriod}
            @test all(collect(pds_osc[k]) == ops[l] for (k, l) in enumerate(idx))
            @test first(pds_osc[1]) == ops[41]
            @test last(pds_osc[1]) == ops[43]
            @test length(pds_osc[1]) == 3
            @test repr(pds_osc[3]) == "sp2-br1-rp1-sc1-part3"

            @test length(pds_osc) == 3
            @test isa(
                partition_duration(osc, 6),
                TimeStruct.PartitionDurationIterator{
                    TimeStruct.StratNodeReprOpScenario{
                        Int,
                        TimeStruct.OperationalScenario{Int,SimpleTimes{Int}},
                    },
                    Int,
                    FixedProfile{Int},
                },
            )
            @test eltype(partition_duration(osc, 6)) == TimeStruct.StratNodeReprOpScenPart
            @test all(sum(duration(t) for t in pd) >= 6 for pd in pds_osc)

            # Test of the iterator invariants
            pds_tl = partition_duration(ts, 6)
            pds_sp = [pd for pd in partition_duration(sp, 6)]
            pds_rp = [pd for pd in partition_duration(rp, 6)]
            @test length(pds_tl) == 36
            @test length(pds_sp) == 12
            @test length(pds_rp) == 6
            @test all(pds_sp[k] == pds_tl[k+12] for k in 1:3)
            @test all(pds_rp[k] == pds_tl[k+12] for k in 1:3)
            @test all(pds_osc[k] == pds_tl[k+12] for k in 1:3)
        end

        # Structures without a partition type throw an `ArgumentError`, also when their
        # `iterate` does not accept `nothing` as state
        @testset "Partitions - unsupported structures" begin
            cal = CalendarTimes(Dates.DateTime(2024, 1, 1), 4, Dates.Hour(1))
            tree = TwoLevelTree(TreeNode(1, ts_ops, [1.0], TreeNode(1, ts_ops)))
            scen = first(strategic_scenarios(tree))
            @test_throws ArgumentError collect(partition_duration(ts_ops, 6))
            @test_throws ArgumentError collect(partition_duration(cal, 2))
            @test_throws ArgumentError collect(partition_duration(scen, 6))
        end
    end
end

@testitem "Indexing of operational structures" begin
    using Dates

    periods = SimpleTimes(10, 1)

    @test periods[1] == first(periods)
    @test periods[10] == last(periods)

    year = CalendarTimes(DateTime(2024, 1, 1), 12, Month(1))
    @test year[5] == collect(year)[5]

    two_level = TwoLevel(5, 100, SimpleTimes(5, 1))

    scen = first(opscenarios(two_level))
    @test scen[1] == first(two_level)
end

@testitem "Discounting" begin
    using Unitful

    uniform_years = TwoLevel(10, 1, SimpleTimes(1, 1))  # 10 years with duration of 1 year
    uniform_years_tlt = TwoLevelTree(1, ones(Int, 9)*2, SimpleTimes(1, 1))
    disc = Discounter(0.04, 1, uniform_years)
    disc_tlt = Discounter(0.04, 1, uniform_years_tlt)

    δ = 1 / 1.04
    for (i, t) in enumerate(uniform_years)
        @test discount(disc, t) == δ^(i - 1)
    end

    @test sum(
        discount(sp, uniform_years, 0.06; type = "avg_year") for
        sp in strat_periods(uniform_years)
    ) ≈ 7.8017 atol = 1e-3

    @test sum(objective_weight(t, disc) for t in uniform_years) ≈ 8.435 atol = 1e-3
    @test sum(objective_weight(t, disc_tlt) for t in uniform_years_tlt) ≈ 8.435 atol = 1e-3

    uniform_day = SimpleTimes(24, 1)
    periods = TwoLevel(10, 5 * 8760, uniform_day)
    periods_tlt = TwoLevelTree(5 * 8760, ones(Int, 9)*2, uniform_day)

    @test sum(
        objective_weight(sp, periods, 0.04; timeunit_to_year = 1 / 8760, type = "start") for
        sp in strat_periods(periods)
    ) ≈ 4.825 atol = 1e-3
    @test sum(
        objective_weight(
            sp,
            periods_tlt,
            0.04;
            timeunit_to_year = 1 / 8760,
            type = "start",
        ) for sp in strat_periods(periods_tlt)
    ) ≈ 4.825 atol = 1e-3

    @test sum(
        objective_weight(t, periods, 0.04; timeunit_to_year = 1 / 8760, type = "start") /
        (length(uniform_day) * probability(t) * multiple(t)) for t in periods
    ) ≈ 4.825 atol = 1e-3
    @test sum(
        objective_weight(
            t,
            periods_tlt,
            0.04;
            timeunit_to_year = 1 / 8760,
            type = "start",
        ) / (length(uniform_day) * probability(t) * multiple(t) / probability_branch(t)) for
        t in periods_tlt
    ) ≈ 4.825 atol = 1e-3

    @test sum(
        objective_weight(sp, periods, 0.04; timeunit_to_year = 1 / 8760, type = "avg_year")
        for sp in strat_periods(periods)
    ) ≈ 4.468 atol = 1e-3
    @test sum(
        objective_weight(
            sp,
            periods_tlt,
            0.04;
            timeunit_to_year = 1 / 8760,
            type = "avg_year",
        ) for sp in strat_periods(periods_tlt)
    ) ≈ 4.468 atol = 1e-3

    @test sum(
        objective_weight(sp, periods, 0.04; timeunit_to_year = 1 / 8760, type = "avg") for
        sp in strat_periods(periods)
    ) ≈ 4.382 atol = 1e-3
    @test sum(
        objective_weight(sp, periods_tlt, 0.04; timeunit_to_year = 1 / 8760, type = "avg")
        for sp in strat_periods(periods_tlt)
    ) ≈ 4.382 atol = 1e-3

    oscs = OperationalScenarios(2, uniform_day)
    periods = TwoLevel(10, 5 * 8760, oscs)
    periods_tlt = TwoLevelTree(5 * 8760, ones(Int, 9)*2, oscs)

    @test sum(
        objective_weight(t, periods, 0.04; timeunit_to_year = 1 / 8760, type = "start") /
        (length(oscs) * probability(t) * multiple(t)) for t in periods
    ) ≈ 4.825 atol = 1e-3
    @test sum(
        objective_weight(
            t,
            periods_tlt,
            0.04;
            timeunit_to_year = 1 / 8760,
            type = "start",
        ) / (length(oscs) * probability(t) * multiple(t) / probability_branch(t)) for
        t in periods_tlt
    ) ≈ 4.825 atol = 1e-3

    rps = RepresentativePeriods(2, 1, uniform_day)
    periods = TwoLevel(10, 5 * 8760, rps)
    periods_tlt = TwoLevelTree(5 * 8760, ones(Int, 9)*2, rps)

    @test sum(
        objective_weight(t, periods, 0.04; timeunit_to_year = 1 / 8760, type = "start") /
        (length(rps) * probability(t) * multiple(t)) for t in periods
    ) ≈ 4.825 atol = 1e-3
    @test sum(
        objective_weight(
            t,
            periods_tlt,
            0.04;
            timeunit_to_year = 1 / 8760,
            type = "start",
        ) / (length(rps) * probability(t) * multiple(t) / probability_branch(t)) for
        t in periods_tlt
    ) ≈ 4.825 atol = 1e-3

    uniform_day = SimpleTimes(24, 1u"hr")
    periods_unit = TwoLevel(10, 365.125u"d", uniform_day)

    @test sum(objective_weight(sp, disc) for sp in strat_periods(periods_unit)) ≈ 8.435 atol =
        1e-3

    simple = SimpleTimes(10, 2)
    for sp in strat_periods(simple)
        for t in sp
            @test discount(sp, simple, 0.05) == discount(t, simple, 0.05)
            @test discount(sp, simple, 0.05; type = "avg") ==
                  discount(t, simple, 0.05; type = "avg")
        end
    end

    uniform_day = SimpleTimes(24, 1)
    periods = TwoLevel(3, 5, uniform_day, op_per_strat = 8760)
    for sp in strat_periods(periods)
        for t in sp
            @test discount(sp, periods, 0.05) == discount(t, periods, 0.05)
            @test discount(sp, periods, 0.05; type = "avg") ==
                  discount(t, periods, 0.05; type = "avg")
        end
    end
    per = TimeStruct.OperationalPeriod(5, TimeStruct.SimplePeriod(1, 1), 1.0)
    @test_throws ErrorException TimeStruct._sp_period(per, periods)

    tree = TwoLevelTree(5, [2, 3], SimpleTimes(7, 1); op_per_strat = 365.0)
    for sp in strat_periods(tree)
        sp_per = strat_periods(periods)[TimeStruct._strat_per(sp)]
        @test discount(sp, tree, 0.05) == discount(sp_per, periods, 0.05)
        @test discount(sp, tree, 0.05; type = "avg") ==
              discount(sp_per, periods, 0.05; type = "avg")
        for t in sp
            @test discount(sp, tree, 0.05) == discount(t, tree, 0.05)
            @test discount(sp, tree, 0.05; type = "avg") ==
                  discount(t, tree, 0.05; type = "avg")
        end
    end
    per = TimeStruct.TreePeriod(2, 3, TimeStruct.SimplePeriod(1, 1), 1.0, 1.0)
    @test_throws ErrorException TimeStruct._sp_period(per, tree)
end

@testitem "Start and end times" begin
    using Unitful
    using Dates

    uniform_day = SimpleTimes(24, 1)
    periods = TwoLevel(10, 8760, uniform_day)

    start_t = collect(start_oper_time(t, periods) for t in periods)
    end_t = collect(end_oper_time(t, periods) for t in periods)
    @test start_t[26] == end_t[25]

    uniform_day = SimpleTimes(24, 1u"hr")
    periods_unit = TwoLevel(10, 365.125u"d", uniform_day)
    start_t = collect(start_oper_time(t, periods_unit) for t in periods_unit)
    end_t = collect(end_oper_time(t, periods_unit) for t in periods_unit)
    @test start_t[26] == end_t[25]

    tsc = TwoLevel(3, 168u"hr", OperationalScenarios(3, SimpleTimes(7, 24u"hr")))
    start_t = collect(start_oper_time(t, tsc) for t in tsc)
    end_t = collect(end_oper_time(t, tsc) for t in tsc)
    @test start_t[1] == 0u"hr"
    @test end_t[1] == 24u"hr"
    @test start_t[9] == end_t[8]

    trep = TwoLevel(3, 10, RepresentativePeriods(2, 5, SimpleTimes(5, 1)))
    for t in trep
        @test end_oper_time(t, trep) - start_oper_time(t, trep) == duration(t)
    end

    year = CalendarTimes(DateTime(2024, 1, 1), 12, Month(1))
    start_t = collect(start_oper_time(t, year) for t in year)
    end_t = collect(end_oper_time(t, year) for t in year)

    @test start_t[3] == (31 + 29) * 24
    for t in year
        @test end_oper_time(t, year) - start_oper_time(t, year) == duration(t)
    end

    reg_tree = TwoLevelTree(5, [3, 2], SimpleTimes(5, 1))
    for t in reg_tree
        @test end_oper_time(t, reg_tree) - start_oper_time(t, reg_tree) == duration(t)
    end
end

@testitem "Dataframes" begin
    using DataFrames
    using Unitful
    ts = SimpleTimes(24, 1)
    df1 = DataFrame(period = [t for t in ts], value = rand(24))
    TimeStruct.expand_dataframe!(df1, ts)
    @test df1[!, :oper_period] == [i for i in 1:24]
    @test hasproperty(df1, :duration)
    @test hasproperty(df1, :start_time)
    @test hasproperty(df1, :end_time)

    twolevel = TwoLevel(5, 24, OperationalScenarios(3, SimpleTimes(6, 4)))
    df2 = DataFrame(period = [t for t in twolevel], value = rand(length(twolevel)))
    TimeStruct.expand_dataframe!(df2, twolevel)
    @test hasproperty(df2, :strategic_period)
    @test hasproperty(df2, :op_scenario)
    @test hasproperty(df2, :oper_period)
    @test hasproperty(df2, :duration)
    @test hasproperty(df2, :start_oper_time)
    @test hasproperty(df2, :end_oper_time)

    scen = OperationalScenarios(5, SimpleTimes(4, [2.0u"hr", 3.5u"hr", 10u"hr", 20u"hr"]))
    df3 = DataFrame(per = [t for t in scen], value = rand(length(scen)))
    TimeStruct.expand_dataframe!(df3, scen)
    @test hasproperty(df3, :op_scenario)
    @test hasproperty(df3, :oper_period)
    @test hasproperty(df3, :duration)
    @test hasproperty(df3, :start_time)
    @test hasproperty(df3, :end_time)

    sps = strat_periods(twolevel)
    df4 = DataFrame(strat = [sp for sp in sps], val = rand(length(sps)))
    TimeStruct.expand_dataframe!(df4, twolevel)
    @test hasproperty(df4, :strategic_period)
    @test hasproperty(df4, :duration)
    @test hasproperty(df4, :start_time)
end

@testitem "Hashing of periods" begin
    using Dates

    day = SimpleTimes(24, 1)
    cal = CalendarTimes(DateTime(2024, 1, 1), 12, Hour(1))
    osc = OperationalScenarios(3, day)
    rp_osc = RepresentativePeriods(2, 8760, [0.5, 0.5], [osc, osc])
    two_level = TwoLevel(3, 8760, rp_osc)
    tree = regular_tree(2, [3, 2], RepresentativePeriods(2, 8760, [0.5, 0.5], [day, day]))
    sps = strat_periods(two_level)

    # The periods of each kind, collected twice (as new objects) to compare with
    function periods()
        return [
            collect(day),
            collect(cal),
            collect(osc),
            collect(two_level),
            collect(tree),
            collect(opscenarios(osc)),
            collect(sps),
            [rp for sp in sps for rp in repr_periods(sp)],
            [sc for sp in sps for rp in repr_periods(sp) for sc in opscenarios(rp)],
            collect(strat_nodes(tree)),
            collect(strategic_scenarios(tree)),
            [pd for sp in sps for pd in partition_duration(sp, 4)],
            [pd for n in strat_nodes(tree) for pd in partition_duration(n, 4)],
        ]
    end
    for (xs, ys) in zip(periods(), periods())
        # Equal periods have equal hashes
        @test all(isequal(x, y) && hash(x) == hash(y) for (x, y) in zip(xs, ys))
        # Distinct periods have distinct hashes (no collisions within a structure)
        @test length(unique(hash.(xs))) == length(xs)
        # Dictionaries keyed by periods (and tuples with periods)
        d = Dict(("n", x) => k for (k, x) in enumerate(xs))
        @test all(d[("n", y)] == k for (k, y) in enumerate(ys))
    end

    # The time structure a period holds is not hashed: strategic periods that only
    # differ in their operational periods hash alike (and are not equal)
    sp = first(sps)
    sp_other = TimeStruct.StrategicPeriod(sp.sp, sp.duration, sp.mult_sp, SimpleTimes(5, 1))
    @test hash(sp_other) == hash(sp)
    @test !isequal(sp_other, sp)

    # Periods defined outside TimeStruct are hashed by their fields as well
    struct _NamedPeriod <: TimeStruct.TimePeriod
        name::String
        op::Int
    end
    named = [_NamedPeriod(n, k) for n in ("a", "b") for k in 1:3]
    @test length(unique(hash.(named))) == length(named)
    @test hash(_NamedPeriod("a", 1)) == hash(_NamedPeriod("a", 1))
end

@testitem "Identification of operational structures" begin
    using Dates

    day = SimpleTimes(24, 1)
    cal = CalendarTimes(DateTime(2024, 1, 1), 24, Hour(1))
    osc = OperationalScenarios(2, day)
    rps = RepresentativePeriods(2, 8760, [0.5, 0.5], [day, day])
    rps_osc = RepresentativePeriods(2, 8760, [0.5, 0.5], [day, osc])

    # Operational structures
    for (ts, has_osc, has_rp) in [
        (day, false, false),
        (cal, false, false),
        (osc, true, false),
        (rps, false, true),
        (rps_osc, true, true),
    ]
        @test has_opscenarios(ts) == has_osc
        @test has_repr_periods(ts) == has_rp
    end

    # Strategic structures, in which only the last strategic period/node includes the
    # operational scenarios and representative periods
    two_level = TwoLevel([day, rps_osc])
    tree = TwoLevelTree(TreeNode(1, day, [TreeNode(1, day), TreeNode(1, rps_osc)]))
    for (ts, sps) in [(two_level, strat_periods(two_level)), (tree, strat_nodes(tree))]
        @test has_opscenarios(ts) && has_repr_periods(ts)
        sp_1, sp_2 = first(sps), last(sps)
        @test !has_opscenarios(sp_1) && !has_repr_periods(sp_1)
        @test has_opscenarios(sp_2) && has_repr_periods(sp_2)
        @test operational_type(sp_1) == typeof(day)
        @test operational_type(sp_2) == typeof(rps_osc)
        @test operational_type(first(opscenarios(sp_1))) == typeof(day)

        # Representative periods and operational scenarios of a strategic period
        rp_1, rp_2 = repr_periods(sp_2)
        @test !has_opscenarios(rp_1) && has_opscenarios(rp_2)
        @test !has_repr_periods(rp_2)
        @test operational_type(rp_1) == typeof(day)
        @test operational_type(rp_2) == typeof(osc)
        sc = first(opscenarios(rp_2))
        @test !has_opscenarios(sc) && !has_repr_periods(sc)
        @test operational_type(sc) == typeof(day)
        @test operational_type(first(opscenarios(rp_1))) == typeof(day)
    end
    for ts in [TwoLevel(2, 1, day), TwoLevelTree(1, [2], day)]
        @test !has_opscenarios(ts) && !has_repr_periods(ts)
        @test operational_type(first(strat_periods(ts))) == typeof(day)
    end

    # Strategic scenarios, in which only the second scenario of the tree includes the
    # operational scenarios and representative periods
    scen_1, scen_2 = strategic_scenarios(tree)
    @test !has_opscenarios(scen_1) && !has_repr_periods(scen_1)
    @test has_opscenarios(scen_2) && has_repr_periods(scen_2)
    scen = first(strategic_scenarios(two_level))
    @test has_opscenarios(scen) && has_repr_periods(scen)
    scen = first(strategic_scenarios(day))
    @test !has_opscenarios(scen) && !has_repr_periods(scen)

    # Strategic scenarios do not have a unique operational time structure
    @test_throws MethodError operational_type(scen_1)
    @test_throws MethodError operational_type(scen)

    # Periods of operational structures and single periods
    rp_1, rp_2 = repr_periods(rps_osc)
    @test !has_opscenarios(rp_1) && has_opscenarios(rp_2)
    @test operational_type(rp_1) == typeof(day)
    @test operational_type(rp_2) == typeof(osc)
    @test operational_type(first(opscenarios(rp_2))) == typeof(day)
    sc = first(opscenarios(osc))
    @test !has_opscenarios(sc) && !has_repr_periods(sc)
    @test operational_type(sc) == typeof(day)
    @test operational_type(first(opscenarios(day))) == typeof(day)
    sp = first(strat_periods(osc))
    @test has_opscenarios(sp) && !has_repr_periods(sp)
    @test operational_type(sp) == typeof(osc)
    rp = first(repr_periods(osc))
    @test has_opscenarios(rp) && !has_repr_periods(rp)
    @test operational_type(rp) == typeof(osc)
end

@run_package_tests
Aqua.test_all(TimeStruct; ambiguities = false, unbound_args = false)
