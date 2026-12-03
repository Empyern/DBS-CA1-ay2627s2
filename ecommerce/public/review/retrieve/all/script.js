// TODO: Implement the necessary code to retrieve and
// display all reviews for a product, along with their comments.
document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }
  const username = localStorage.getItem("username") || "User";
  document.getElementById("navUsername").textContent = username;
  loadReviews();
});

async function loadReviews() {
  const token = localStorage.getItem("token");

  try {
    const res = await fetch("/api/review/retrieve/all", {
      headers: { Authorization: `Bearer ${token}` },
    });

    const data = await res.json();

    if (data.success) {
      renderReviews(data.reviews);
    } else {
      showError(data.message);
    }
  } catch (err) {
    console.error("Error fetching reviews:", err);
    showError("Failed to load reviews. Please try again.");
  }
}

function renderReviews(reviews) {
  const reviewContainer = document.getElementById("reviewContainer");
  if (reviews.length === 0) {
    reviewContainer.innerHTML = `
        <div class="no-results">
            <h3>No reviews available.</h3>
            <p> Try reviewing some products first. </p>
        </div>
        `;
    return;
  }
  reviewContainer.innerHTML = reviews
    .map((review) => {
      const rating = review.rating;

      // AI magic, who knows. Like Technology, it is magic how it works but it does so
      // And thus it shall not be touched nor questioned.
      const stars = Array.from(
        { length: 5 },
        (_, index) => `
        <svg aria-hidden="true" viewBox="0 0 24 24" width="20" height="20" style="vertical-align: middle; fill: ${index < rating ? "#f5c518" : "#d1d5db"}">
          <path d="M12 2.25 14.93 8.19l6.57.95-4.75 4.63 1.12 6.54L12 17.22l-5.87 3.09 1.12-6.54L2.5 9.14l6.57-.95L12 2.25Z"></path>
        </svg>
      `,
      ).join("");

      return `
    <div class="review-card">
        <h4>Review ID: ${review.id}</h4>
        <p>Product Name: ${review.name}</p>
        <p>Rating: <span role="img" aria-label="${rating} out of 5 stars">${stars}</span></p>
        <p>Review Text: ${review.reviewText}</p>
        <p>Last Updated: ${formatTimestamp(review.updatedAt)}</p>
        <button onclick="goToUpdateReview(${review.id})">Update Review</button>
        <button onclick="goToDeleteReview(${review.id})">Delete Review</button>
    </div>
    `;
    })
    .join("");
}

function goToUpdateReview(reviewId) {
  localStorage.setItem("selectedReviewId", reviewId);
  window.location.href = `/review/update`;
}

function goToDeleteReview(reviewId) {
  localStorage.setItem("selectedReviewId", reviewId);
  window.location.href = `/review/delete`;
}

function formatTimestamp(value) {
  const timestamp = new Date(value);
  return Number.isNaN(timestamp.getTime())
    ? String(value)
    : timestamp.toLocaleString();
}

function showError(msg) {
  const el = document.getElementById("message");
  el.textContent = msg;
  el.className = "message error";
}
