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

const getAllReviews = async (memberId) => {
  const result = await query("SELECT * FROM get_reviews($1)", [memberId]);
  console.log(result.rows);
  return result.rows;
};

const updateReview = async (memberId, reviewId, rating, reviewText) => {
  const result = await query("CALL update_review($1, $2, $3, $4, NULL)", [
    memberId,
    reviewId,
    rating,
    reviewText,
  ]);
  return result.rows[0].pMessage;
};

const deleteReview = async (memberId, reviewId) => {
  const result = await query("CALL delete_review($1, $2, NULL)", [
    memberId,
    reviewId,
  ]);
  return result.rows[0].pMessage;
};

module.exports = { createReview, getAllReviews, updateReview, deleteReview };
