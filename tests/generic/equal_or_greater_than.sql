{% test equal_or_greater_than(model, column_name, column_name_2) %}

    select * from {{ model }} where {{ column_name }} < {{ column_name_2 }}

{% endtest %}