{% test column_equals_sum(model, column_name, column_name_2, column_name_3, epsilon=0.0001) %}

select
    {{ column_name }},
    {{ column_name_2 }},
    {{ column_name_3 }},
    {{ column_name_2 }} + {{ column_name_3 }} as calculated_sum,
    abs({{ column_name }} - ({{ column_name_2 }} + {{ column_name_3 }})) as difference
from {{ model }}
where abs({{ column_name }} - ({{ column_name_2 }} + {{ column_name_3 }})) > {{ epsilon }}

{% endtest %}