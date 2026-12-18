const reviewModel = require("../models/reviewModel");

const createReview = async (req, res) => {
  try {
    const { productId, rating, review } = req.body;
    const memberId = req.user.id;
    const message = await reviewModel.createReview(
      memberId,
      productId,
      rating,
      review,
    );

    return res.status(201).json({
      success: true,
      message: message,
    });
  } catch (error) {
    console.error("Error creating review:", error);
    return res.status(500).json({ success: false, message: error.message });
  }
};

const getAllReviews = async (req, res) => {
  try {
    const reviews = await reviewModel.getAllReviews(req.user.id);

    return res.status(200).json({ success: true, reviews });
  } catch (err) {
    return res.status(500).json({ success: false, message: err.message });
  }
};

const updateReview = async (req, res) => {
  try {
    const reviewId = req.params.id;
    const { rating, review } = req.body;
    const memberId = req.user.id;

    const message = await reviewModel.updateReview(
      memberId,
      reviewId,
      rating,
      review,
    );
    return res.status(200).json({ success: true, message: message });
  } catch (error) {
    console.error("Error updating review:", error);
    return res.status(500).json({ success: false, message: error.message });
  }
};

const deleteReview = async (req, res) => {
  try {
    const reviewId = req.params.id;
    const memberId = req.user.id;
    const message = await reviewModel.deleteReview(memberId, reviewId);
    console.log();
    return res.status(200).json({ success: true, message: message });
  } catch (error) {
    console.error("Error deleting review:", error);
    return res.status(500).json({ success: false, message: error.message });
  }
};

module.exports = { createReview, getAllReviews, updateReview, deleteReview };
