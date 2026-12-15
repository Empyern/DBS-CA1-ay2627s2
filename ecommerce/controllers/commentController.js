const commentModel = require("../models/commentModel");

const createComment = async (req, res) => {
  try {
    const { productId, reviewId, parentCommentId, comment } = req.body || {};

    const message = await commentModel.createComment(
      req.user.id,
      productId,
      reviewId,
      parentCommentId,
      comment,
    );
    return res.status(201).json({
      success: true,
      message,
    });
  } catch (error) {
    console.error("Error creating comment:", error);
    return res.status(500).json({ success: false, message: error.message });
  }
};

const deleteComment = async (req, res) => {
  try {
    const { productId, commentId } = req.body || {};

    const message = await commentModel.deleteComment(
      req.user.id,
      productId,
      commentId,
    );
    return res.json({ success: true, message });
  } catch (error) {
    console.error("Error deleting comment:", error);
    return res.status(500).json({ success: false, message: error.message });
  }
};

module.exports = { createComment, deleteComment };
