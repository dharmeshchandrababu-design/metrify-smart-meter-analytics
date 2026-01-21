{{ config(materialized='table') }}

with base as (

    select *
    from {{ ref('fct_smart_meter_billing') }}

),

aggregated as (

    select
        meter_id,
        reading_date,

        -- actual measured consumption (all readings)
        sum(consumption_kwh) as daily_kwh_total,

        sum(
            case
                when tariff_period = 'peak'
                then consumption_kwh
                else 0
            end
        ) as daily_kwh_peak,

        sum(
            case
                when tariff_period = 'off_peak'
                then consumption_kwh
                else 0
            end
        ) as daily_kwh_off_peak,

        -- billable consumption (after rules)
        sum(billable_consumption_kwh) as billable_kwh_total,

        sum(
            case
                when tariff_period = 'peak'
                then billable_consumption_kwh
                else 0
            end
        ) as billable_kwh_peak,

        sum(
            case
                when tariff_period = 'off_peak'
                then billable_consumption_kwh
                else 0
            end
        ) as billable_kwh_off_peak,

        -- interval counts
        count(*) as num_intervals,

        sum(
            case
                when is_billable then 1
                else 0
            end
        ) as num_billable_intervals,

        sum(
            case
                when not is_billable then 1
                else 0
            end
        ) as num_non_billable_intervals,

        -- quality context
        sum(quality_issue_count) as total_quality_issues

    from base
    group by
        meter_id,
        reading_date

)

select *
from aggregated

