-- Pedidos criados num dia (fuso de São Paulo). Simula a extração de um banco transacional.
SELECT
  order_id,
  user_id,
  status,
  gender,
  created_at,
  returned_at,
  shipped_at,
  delivered_at,
  num_of_item
FROM `bigquery-public-data.thelook_ecommerce.orders`
WHERE DATE(created_at, 'America/Sao_Paulo') = @data_referencia
