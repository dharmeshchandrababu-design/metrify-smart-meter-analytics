{{ config(materialized='view') }}

with base as (

    select *
    from {{ ref('stg_smart_meter_readings') }}

),

-- Detect duplicate readings (same meter & timestamp)

duplicates as (

    select
        *,
        count(*) over (
            partition by meter_id, reading_timestamp
        ) as interval_row_count,

        count(distinct consumption_kwh) over (
            partition by meter_id, reading_timestamp
        ) as distinct_consumption_count
    from base

),


-- Detect gaps between consecutive readings per meter

gaps as (

    select
        *,
        lag(reading_timestamp) over (
            partition by meter_id
            order by reading_timestamp
        ) as prev_reading_timestamp
    from duplicates

),

-- Calculate gap duration in minutes

gap_flags as (

    select
        *,
        datediff(
            'minute',
            prev_reading_timestamp,
            reading_timestamp
        ) as gap_minutes
    from gaps

),


-- Calculate meter-specific p99 consumption threshold

meter_thresholds as (

    select
        meter_id,
        percentile_cont(0.99) within group (
            order by consumption_kwh
        ) as p99_consumption_kwh
    from base
    where consumption_kwh >= 0
      and is_estimated = false
    group by meter_id

),


-- Join thresholds back and flag extreme spikes

spike_flags as (

    select
        g.*,
        t.p99_consumption_kwh,
        case
            when t.p99_consumption_kwh is not null
             and g.consumption_kwh > t.p99_consumption_kwh * 1.5
            then true
            else false
        end as is_extreme_spike
    from gap_flags g
    left join meter_thresholds t
        on g.meter_id = t.meter_id

)

select
    reading_id,
    meter_id,
    reading_timestamp,
    reading_date,
    consumption_kwh,
    voltage,
    reading_type,
    region,

    -- row-level flags from staging
    is_estimated,
    is_negative_consumption,
    is_out_of_expected_date_range,
    is_missing_consumption,

    -- duplicate detection
    interval_row_count > 1
    and distinct_consumption_count = 1
    as is_exact_duplicate,

    interval_row_count > 1
    and distinct_consumption_count > 1
    as is_conflicting_duplicate,
    
    -- gap detection
    gap_minutes,
    gap_minutes > 60 as has_gap_gt_60min,

    -- spike detection
    p99_consumption_kwh,
    is_extreme_spike,

    -- consolidated indicators
    (
        is_estimated
        or is_negative_consumption
        or is_out_of_expected_date_range
        or is_missing_consumption
        or (interval_row_count > 1)
        or (gap_minutes > 60)
        or is_extreme_spike
    ) as has_any_quality_issue, -- to indicate whether any quality issue exists

    (
        cast(is_estimated as int)
      + cast(is_negative_consumption as int)
      + cast(is_out_of_expected_date_range as int)
    + cast(is_missing_consumption as int)
      + cast(interval_row_count > 1 as int)
      + cast(gap_minutes > 60 as int)
      + cast(is_extreme_spike as int)
    ) as quality_issue_count -- to indicate severity by counting number of issues

from spike_flags