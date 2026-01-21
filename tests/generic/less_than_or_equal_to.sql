{% test less_than_or_equal_to(model, column_name, column_name_2) %}

    select * from {{ model }} where {{ column_name }} > {{ column_name_2 }}

{% endtest %}