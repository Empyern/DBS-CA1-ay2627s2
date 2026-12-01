const { query } = require("../config/database");

const createReview = async (memberId, productId, rating, reviewText) => {
  const result = await query("CALL create_review($1, $2, $3, $4, NULL)", [
    memberId,
    productId,
    rating,
    reviewText,
  ]);
  return result.rows[0].pMessage;
};

const getAllReviews = async () => {
  const result = await query("SELECT * FROM get_reviews()");
  console.log(result.rows);
  return result.rows;
};
module.exports = { createReview, getAllReviews };
