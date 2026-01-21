{{ config(materialized='view') }}

with base as (

    select *
    from {{ ref('int_smart_meter_readings_quality') }}

),

derived_time as (

    select
        *,

        extract(hour from reading_timestamp) as hour_of_day,

        -- DuckDB: Monday = 1, Sunday = 7
        extract(dow from reading_timestamp) as day_of_week,
        
        --can be also extended for holiday detection if holiday calendar is available
        case
            when extract(dow from reading_timestamp) between 1 and 5
            then true
            else false
        end as is_weekday

    from base

),

tariff_classification as (

    select
        *,

        case
            when is_weekday = true
             and (
                    (hour_of_day >= 6  and hour_of_day < 9)
                 or (hour_of_day >= 17 and hour_of_day < 20)
                 )
            then 'peak'
            else 'off_peak'
        end as tariff_period

    from derived_time

),

billability as (

    select
        *,

        case
            when is_estimated
              or is_missing_consumption
              or is_negative_consumption
              or is_out_of_expected_date_range
              or is_extreme_spike
              or is_exact_duplicate
              or is_conflicting_duplicate
            then false
            else true
        end as is_billable

    from tariff_classification

)

select
    reading_id,
    meter_id,
    reading_timestamp,
    reading_date,
    region,

    -- tariff info
    tariff_period,
    is_weekday,

    -- raw & derived measures
    consumption_kwh,
    voltage,

    -- billability
    is_billable,

    case
        when is_billable then consumption_kwh
        else 0
    end as billable_consumption_kwh,

    -- quality context (kept for auditability)
    is_estimated,
    is_missing_consumption,
    is_negative_consumption,
    is_out_of_expected_date_range,
    is_exact_duplicate,
    is_conflicting_duplicate,
    gap_minutes,
    has_gap_gt_60min,
    is_extreme_spike,
    quality_issue_count

from billability
