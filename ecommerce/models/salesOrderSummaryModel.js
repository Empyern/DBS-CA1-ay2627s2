const { query } = require("../config/database");

const getSalesOrderSummary = async (filters) => {
  const values = filters || {};
  const result = await query(
    `SELECT * FROM public.get_sale_order_summary(
      $1, $2, $3, $4, $5, $6
    )`,
    [
      values.startDate,
      values.endDate,
      values.productType,
      values.gender,
      values.status,
      values.sortBy,
    ],
  );
  return result.rows;
};

module.exports = { getSalesOrderSummary };
