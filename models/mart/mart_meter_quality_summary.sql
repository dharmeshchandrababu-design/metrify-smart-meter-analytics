{{ config(materialized='table') }}

with base as (

    select *
    from {{ ref('int_smart_meter_readings_quality') }}

),

aggregated as (

    select
        meter_id,

        count(*) as total_readings,

        -- row-level issues
        sum(case when is_estimated then 1 else 0 end) as estimated_count,
        sum(case when is_missing_consumption then 1 else 0 end) as missing_consumption_count,
        sum(case when is_negative_consumption then 1 else 0 end) as negative_consumption_count,
        sum(case when is_out_of_expected_date_range then 1 else 0 end) as out_of_range_date_count,

        -- duplicates
        sum(case when is_exact_duplicate then 1 else 0 end) as exact_duplicate_count,
        sum(case when is_conflicting_duplicate then 1 else 0 end) as conflicting_duplicate_count,

        -- gaps
        sum(case when gap_minutes > 15 then 1 else 0 end) as gap_gt_15min_count,
        sum(case when gap_minutes > 60 then 1 else 0 end) as gap_gt_60min_count,

        -- spikes
        sum(case when is_extreme_spike then 1 else 0 end) as extreme_spike_count,

        -- consolidated
        sum(case when has_any_quality_issue then 1 else 0 end) as readings_with_any_issue

    from base
    group by meter_id

),

scored as (

    select
        *,

        case
            when total_readings = 0 then null
            else round(
                1 - (readings_with_any_issue::double / total_readings),
                4
            )
        end as meter_health_score

    from aggregated

)

select *
from scored
order by meter_health_score asc
