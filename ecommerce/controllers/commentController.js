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
    switch (error.code) {
      case "P0002":
        return res.status(404).json({ success: false, message: error.message });
      case "42501":
        return res.status(403).json({ success: false, message: error.message });
      case "22023":
        return res.status(400).json({ success: false, message: error.message });
      default:
        return res.status(500).json({ success: false, message: error.message });
    }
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
    switch (error.code) {
      case "P0002":
        return res.status(404).json({ success: false, message: error.message });
      case "42501":
        return res.status(403).json({ success: false, message: error.message });
      case "23505":
        return res.status(409).json({ success: false, message: error.message });
      case "22023":
        return res.status(400).json({ success: false, message: error.message });
      default:
        return res.status(500).json({ success: false, message: error.message });
    }
  }
};

module.exports = { createComment, deleteComment };
