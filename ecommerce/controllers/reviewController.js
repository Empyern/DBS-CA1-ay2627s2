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
    switch (error.code) {
      case "23505":
        return res.status(409).json({ success: false, message: error.message });
      case "42501":
        return res.status(403).json({ success: false, message: error.message });
      case "P0002":
        return res.status(404).json({ success: false, message: error.message });
      case "22023":
        return res.status(400).json({ success: false, message: error.message });
      default:
        return res.status(500).json({ success: false, message: error.message });
    }
  }
};

const getAllReviews = async (req, res) => {
  try {
    const reviews = await reviewModel.getAllReviews(req.user.id);

    return res.status(200).json({ success: true, reviews });
  } catch (err) {
    console.error("Error retrieving reviews:", err);
    switch (err.code) {
      case "P0002":
        return res.status(404).json({ success: false, message: err.message });
      case "22023":
        return res.status(400).json({ success: false, message: err.message });
      default:
        return res.status(500).json({ success: false, message: err.message });
    }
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
    switch (error.code) {
      case "42501":
        return res.status(403).json({ success: false, message: error.message });
      case "P0002":
        return res.status(404).json({ success: false, message: error.message });
      case "22023":
        return res.status(400).json({ success: false, message: error.message });
      default:
        return res.status(500).json({ success: false, message: error.message });
    }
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
    switch (error.code) {
      case "42501":
        return res.status(403).json({ success: false, message: error.message });
      case "P0002":
        return res.status(404).json({ success: false, message: error.message });
      default:
        return res.status(500).json({ success: false, message: error.message });
    }
  }
};

module.exports = { createReview, getAllReviews, updateReview, deleteReview };
