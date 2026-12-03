const express = require("express");
const router = express.Router();
const reviewController = require("../controllers/reviewController");
const { verifyToken } = require("../middleware/auth");

router.put("/update/:id", verifyToken, reviewController.updateReview);
router.get("/retrieve/all", verifyToken, reviewController.getAllReviews);
router.post("/create", verifyToken, reviewController.createReview);
router.delete("/delete/:id", verifyToken, reviewController.deleteReview);

module.exports = router;
