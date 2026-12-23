const { query } = require("../config/database");

const createComment = async (
  memberId,
  productId,
  reviewId,
  parentCommentId = null,
  commentText,
) => {
  const result = await query("CALL create_comment($1, $2, $3, $4, $5, NULL)", [
    memberId,
    productId,
    reviewId,
    parentCommentId,
    commentText,
  ]);
  return result.rows[0].pMessage;
};

const deleteComment = async (memberId, productId, commentId) => {
  const result = await query("CALL delete_comment($1, $2, $3, NULL)", [
    memberId,
    productId,
    commentId,
  ]);
  return result.rows[0].pMessage;
};

module.exports = { createComment, deleteComment };
