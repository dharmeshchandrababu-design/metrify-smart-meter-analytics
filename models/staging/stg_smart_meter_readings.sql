{{ config(materialized='view') }}

with source as (

    select *
    from {{ ref('smart_meter_readings') }}

)

select
-- actual raw data
    cast(reading_id as integer) as reading_id,
    meter_id,
    cast(reading_timestamp as timestamp) as reading_timestamp,
    cast(reading_timestamp as date) as reading_date,
    cast(consumption_kwh as double) as consumption_kwh,
    lower(trim(reading_type)) as reading_type,
    upper(trim(region)) as region,
    cast(voltage as double) as voltage,
-- data quality flags
    case when lower(trim(reading_type)) = 'estimated' then true else false end as is_estimated,
    case when consumption_kwh < 0 then true else false end as is_negative_consumption,
    case when reading_timestamp < timestamp '2024-11-01 00:00:00' or reading_timestamp > timestamp '2024-11-07 23:59:59'
              then true else false end as is_out_of_expected_date_range,
    case when consumption_kwh is null then true else false end as is_missing_consumption

from source 