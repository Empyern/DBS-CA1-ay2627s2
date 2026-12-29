let allProducts = [];
let currentProductId = null;

document.addEventListener("DOMContentLoaded", () => {
  const username = localStorage.getItem("username") || "User";
  document.getElementById("navUsername").textContent = username;

  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }

  const productId = new URLSearchParams(window.location.search).get(
    "productId",
  );

  if (productId) {
    currentProductId = productId;
    loadProduct(productId);
  } else {
    loadProducts();
  }
});

async function createComment(reviewId, parentCommentId = null) {
  const input = document.getElementById(`commentText-${reviewId}`);
  const commentText = input ? input.value : "";

  const token = localStorage.getItem("token");
  try {
    const res = await fetch("/api/comment/create", {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        productId: currentProductId,
        reviewId,
        parentCommentId,
        comment: commentText,
      }),
    });
    const data = await res.json();
    if (!res.ok || !data.success) {
      throw new Error(data.message || "Failed to create comment.");
    }

    showMessage(data.message, "success");
    loadProduct(currentProductId);
  } catch (error) {
    console.error("Error creating comment:", error);
    showError(error.message);
  }
}

async function deleteComment(commentId) {
  if (!window.confirm("Delete this comment? Its replies will remain.")) {
    return;
  }

  const token = localStorage.getItem("token");
  try {
    const res = await fetch("/api/comment/delete", {
      method: "DELETE",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ productId: currentProductId, commentId }),
    });
    const data = await res.json();
    if (!res.ok || !data.success) {
      throw new Error(data.message || "Failed to delete comment.");
    }

    showMessage(data.message, "success");
    loadProduct(currentProductId);
  } catch (error) {
    console.error("Error deleting comment:", error);
    showError(error.message);
  }
}

async function loadProduct(productId) {
  const token = localStorage.getItem("token");
  try {
    const res = await fetch(
      `/api/product/retrieve/${encodeURIComponent(productId)}`,
      {
        headers: { Authorization: `Bearer ${token}` },
      },
    );
    const data = await res.json();
    if (!res.ok || !data.success) {
      showError(data.message || "Failed to load product.");
      return;
    }
    renderProduct(data.product, data.reviews || []);
  } catch (error) {
    console.error("Error fetching product:", error);
    showError("Failed to load product. Please try again.");
  }
}

function renderProduct(product, reviews) {
  const grid = document.getElementById("productGrid");
  const countEl = document.getElementById("productCount");
  const filterBar = document.querySelector(".filter-bar");
  const pageTitle = document.querySelector(".page-header h1");
  const pageDescription = document.querySelector(".page-header p");

  if (filterBar) filterBar.style.display = "none";
  if (countEl)
    countEl.textContent = `${reviews.length} review${reviews.length !== 1 ? "s" : ""}`;
  if (pageTitle) pageTitle.textContent = product.name;
  if (pageDescription)
    pageDescription.textContent = "Product details and reviews";

  const imageUrl = getProductImageUrl(product.imageUrl);
  grid.innerHTML = `
    <article class="product-detail-card">
      <div class="product-detail-image">
        <img src="${escapeHtml(imageUrl)}" alt="${escapeHtml(product.name)}">
      </div>
      <div class="product-detail-fields">
        <div><strong>Name</strong><span>${escapeHtml(product.name)}</span></div>
        <div><strong>Description</strong><span>${escapeHtml(product.description || "No description available.")}</span></div>
        <div><strong>Unit Price</strong><span>S$${Number(product.unitPrice).toFixed(2)}</span></div>
        <div><strong>Country</strong><span>${escapeHtml(product.country || "N/A")}</span></div>
        <div><strong>Product Type</strong><span>${escapeHtml(product.productType || "N/A")}</span></div>
        <div><strong>Manufactured On</strong><span>${formatTimestamp(product.manufacturedOn)}</span></div>
      </div>
    </article>
    <h2 class="product-reviews-heading">Reviews For This Product</h2>
    ${
      reviews.length
        ? `<div class="review-list">${reviews.map(renderReview).join("")}</div>`
        : `<div class="no-results"><h3>No reviews available</h3></div>`
    }
  `;
}

function renderReview(review) {
  const rating = Number(review.rating) || 0;
  const stars = Array.from({ length: 5 }, (_, index) =>
    index < rating ? "★" : "☆",
  ).join("");

  const comments = renderCommentTree(review.comments || [], review.id, null);

  return `
    <article class="product-card review-card">
      <div class="product-body">
        <div class="product-name">${escapeHtml(review.memberUsername || "User")}</div>
        <div class="review-rating" aria-label="${rating} out of 5 stars">${stars}</div>
        <div class="product-description">${escapeHtml(review.reviewText || "")}</div>
        <small>Updated: ${formatTimestamp(review.updatedAt)}</small>
        <div class="comments-section">
          <h3>Comments</h3>
          ${comments || "<p>No comments yet.</p>"}
          <form
            class="comment-form"
            onsubmit="event.preventDefault(); submitComment(${review.id});"
          >
            <input id="parentCommentId-${review.id}" type="hidden" value="">
            <textarea
              id="commentText-${review.id}"
              placeholder="Write a comment..."
            ></textarea>
            <button
              id="cancelReply-${review.id}"
              class="comment-action"
              type="button"
              onclick="resetReply(${review.id})"
              hidden
            >
              Cancel reply
            </button>
            <button type="submit" class="btn-review comment-submit">
              Add Comment
            </button>
          </form>
        </div>
      </div>
    </article>
  `;
}

function submitComment(reviewId) {
  const parentId = document.getElementById(`parentCommentId-${reviewId}`);
  return createComment(
    reviewId,
    parentId && parentId.value ? Number(parentId.value) : null,
  );
}

function renderCommentTree(comments, reviewId, parentCommentId) {
  return comments
    .filter((comment) => (comment.parentCommentId ?? null) === parentCommentId)
    .map(
      (comment) => `
      <article class="comment-card">
        <strong>${escapeHtml(comment.memberUsername || "User")}</strong>
        <p>${escapeHtml(comment.comment)}</p>
        <div class="comment-actions">
          <button
            class="comment-action"
            type="button"
            onclick="replyToComment(${reviewId}, ${comment.id})"
          >
            Reply
          </button>
          ${
            comment.canDelete
              ? `<button
                  class="comment-action comment-action-delete"
                  type="button"
                  onclick="deleteComment(${comment.id})"
                >
                  Delete
                </button>`
              : ""
          }
        </div>
        ${renderCommentTree(comments, reviewId, comment.id)}
      </article>
    `,
    )
    .join("");
}

function replyToComment(reviewId, commentId) {
  const parentId = document.getElementById(`parentCommentId-${reviewId}`);
  const textArea = document.getElementById(`commentText-${reviewId}`);
  const cancelButton = document.getElementById(`cancelReply-${reviewId}`);
  if (!parentId || !textArea || !cancelButton) return;

  parentId.value = commentId;
  textArea.placeholder = "Write a reply...";
  cancelButton.hidden = false;
  textArea.focus();
}

function resetReply(reviewId) {
  const parentId = document.getElementById(`parentCommentId-${reviewId}`);
  const textArea = document.getElementById(`commentText-${reviewId}`);
  const cancelButton = document.getElementById(`cancelReply-${reviewId}`);
  if (!parentId || !textArea || !cancelButton) return;

  parentId.value = "";
  textArea.placeholder = "Write a comment...";
  cancelButton.hidden = true;
}

function getProductImageUrl(value) {
  const imageUrl = String(value || "");
  return imageUrl.startsWith("/") || /^https?:\/\//i.test(imageUrl)
    ? imageUrl
    : "/images/product.png";
}

async function loadProducts() {
  const token = localStorage.getItem("token");
  try {
    const res = await fetch("/api/product/retrieve/all", {
      headers: { Authorization: `Bearer ${token}` },
    });
    const data = await res.json();
    if (data.success) {
      allProducts = data.products;
      renderProducts(allProducts);
    } else {
      showError(data.message);
    }
  } catch (err) {
    showError("Failed to load products. Please try again.");
  }
}

function renderProducts(products) {
  const grid = document.getElementById("productGrid");
  const countEl = document.getElementById("productCount");

  countEl.textContent = `Showing ${products.length} product${products.length !== 1 ? "s" : ""}`;

  if (products.length === 0) {
    grid.innerHTML = `
      <div class="no-results">
        <div class="no-results-icon">🔍</div>
        <h3>No products found</h3>
        <p>Try adjusting your search or filter.</p>
      </div>`;
    return;
  }

  grid.innerHTML = products
    .map((p) => {
      const stockClass =
        p.stockQuantity === 0 ? "out" : p.stockQuantity < 20 ? "low" : "";
      const stockLabel =
        p.stockQuantity === 0 ? "Out of Stock" : `${p.stockQuantity} in stock`;
      return `
      <div class="product-card">
        <div class="product-image-wrapper">
          <div class="product-image-placeholder">🍶</div>
          <span class="product-type-badge">${p.productType || "Bottle"}</span>
        </div>
        <div class="product-body">
          <div class="product-name">${p.name}</div>
          <div class="product-description">${p.description || "No description available."}</div>
          <div class="product-country">🌏 Made in ${p.country || "N/A"}</div>
          <div class="product-meta">
            <span class="product-price">S$${parseFloat(p.unitPrice).toFixed(2)}</span>
            <span class="product-stock ${stockClass}">${stockLabel}</span>
          </div>
          <button class="btn-review" onclick="goToReview(${p.id}, '${encodeURIComponent(p.name)}')">
            ✍️ Write a Review
          </button>
          <button class="btn-review" onclick="goToProductReviews(${p.id})">
            View Reviews
          </button>
        </div>
      </div>`;
    })
    .join("");
}

function filterProducts() {
  const search = document.getElementById("searchInput").value.toLowerCase();
  const category = document.getElementById("categoryFilter").value;
  const sort = document.getElementById("sortFilter").value;

  let filtered = allProducts.filter((p) => {
    const matchSearch =
      p.name.toLowerCase().includes(search) ||
      (p.description && p.description.toLowerCase().includes(search));
    const matchCategory = !category || p.productType === category;
    return matchSearch && matchCategory;
  });

  if (sort === "price-asc") filtered.sort((a, b) => a.unitPrice - b.unitPrice);
  else if (sort === "price-desc")
    filtered.sort((a, b) => b.unitPrice - a.unitPrice);
  else if (sort === "name-asc")
    filtered.sort((a, b) => a.name.localeCompare(b.name));

  renderProducts(filtered);
}

function goToReview(productId, productName) {
  localStorage.setItem("selectedProductId", productId);
  localStorage.setItem("selectedProductName", decodeURIComponent(productName));
  window.location.href = "/review/create";
}

function goToProductReviews(productId) {
  window.location.href = `/product/retrieve?productId=${encodeURIComponent(productId)}`;
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}

function showError(msg) {
  const el = document.getElementById("message");
  el.textContent = msg;
  el.className = "message error";
}

function showMessage(msg, type = "success") {
  const el = document.getElementById("message");
  el.textContent = msg;
  el.className = `message ${type}`;
}

function formatTimestamp(value) {
  const timestamp = new Date(value);
  return Number.isNaN(timestamp.getTime())
    ? String(value || "")
    : timestamp.toLocaleString();
}

function escapeHtml(value) {
  return String(value)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#039;");
}
