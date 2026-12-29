const { query } = require("../config/database");

const getAllProducts = async () => {
  const result = await query("SELECT * FROM get_products()");
  return result.rows;
};

const getProductById = async (id) => {
  const result = await query("SELECT * FROM get_product_by_id($1)", [id]);
  return result.rows[0];
};

const getProductWithReviews = async (id) => {
  const [productResult, reviewResult] = await Promise.all([
    query("SELECT * FROM get_product_by_id($1)", [id]),
    query("SELECT * FROM get_product_reviews($1)", [id]),
  ]);

  const product = productResult.rows[0];
  if (!product) {
    throw new Error("Product not found.");
  }

  const reviews = [];
  for (const review of reviewResult.rows) {
    const commentResult = await query(
      "SELECT * FROM get_comments($1)",
      [review.reviewId],
    );

    reviews.push({
      id: review.reviewId,
      rating: review.rating,
      reviewText: review.reviewText,
      createdAt: review.createdAt,
      updatedAt: review.updatedAt,
      memberId: review.memberId,
      memberUsername: review.memberUsername,
      comments: commentResult.rows.map((comment) => ({
        id: comment.commentId,
        parentCommentId: comment.parentCommentId,
        comment: comment.comment == null ? "[deleted]" : comment.comment,
        memberId: comment.memberId,
        memberUsername: comment.memberUsername,
      })),
    });
  }

  return { product, reviews };
};

module.exports = { getAllProducts, getProductById, getProductWithReviews };
