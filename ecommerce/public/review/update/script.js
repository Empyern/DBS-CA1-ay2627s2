// TODO: Implement the code for the review update functionality
document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }
  const username = localStorage.getItem("username") || "User";
  document.getElementById("navUsername").textContent = username;
  renderReviewForm();
});

function renderReviewForm() {
  const reviewId = localStorage.getItem("selectedReviewId");
  const formContainer = document.getElementById("reviewFormContainer");

  formContainer.innerHTML = `
    <h2>Update Review</h2>
    <form id="reviewForm">
      <label for="reviewId">Review ID:</label>
      <input type="text" id="reviewId" name="reviewId" value="${reviewId}" readonly>
      <label for="rating">Rating (1-5):</label>
      <input type="number" id="rating" name="rating" min="1" max="5" step="1" required>
      <label for="review">Review Text:</label>
      <textarea id="review" name="review" required></textarea>
      <button type="submit">Submit Review</button>
    </form>
  `;

  document
    .getElementById("reviewForm")
    .addEventListener("submit", updateReview);
}

async function updateReview(event) {
  event.preventDefault();

  const reviewId = document.getElementById("reviewId").value;
  const rating = document.getElementById("rating").value;
  const review = document.getElementById("review").value.trim();
  const token = localStorage.getItem("token");
  console.log(reviewId, rating, review, token);

  try {
    const res = await fetch(`/api/review/update/${reviewId}`, {
      method: "PUT",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ reviewId, rating, review }),
    });

    const data = await res.json();
    console.log(data);
    if (data.success) {
      alert(data.message, "success");
      window.location.href = "/review/retrieve/all";
    } else {
      showError(data.message || "Failed to update review.");
    }
  } catch (error) {
    console.error("Error updating review:", error);
    showError("Failed to update review. Please try again.");
  }
}

function showError(msg) {
  const el = document.getElementById("message");
  el.textContent = msg;
  el.className = "message error";
}
