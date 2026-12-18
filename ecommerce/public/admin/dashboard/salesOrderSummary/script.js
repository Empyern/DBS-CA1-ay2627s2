// Basic instructions are provided to guide students.
// Students are required to implement any additional code deem necessary
// for their app to work.
document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  const role = localStorage.getItem("role");

  // Redirect non-admins away
  if (!token || parseInt(role) !== 1) {
    window.location.href = "/auth/login";
    return;
  }

  const username = localStorage.getItem("username") || "Admin";
  document.getElementById("navUsername").textContent = username;

  // Set default date range: last 6 months to today
  const today = new Date();
  const sixMonthsAgo = new Date();
  sixMonthsAgo.setMonth(today.getMonth() - 6);

  document.getElementById("endDate").value = formatDate(today);
  document.getElementById("startDate").value = formatDate(sixMonthsAgo);
});

function formatDate(date) {
  return date.toISOString().split("T")[0];
}

// =============================================================
// TODO: Implement this function to load the sales order summary
// This function should:
// 1. Read the filter values from the form
// 2. Send a GET request to the API endpoint with the filters
// 3. Display the results in the table
// 4. Update the stat cards with the summary data
// =============================================================
async function loadSummary() {
  const token = localStorage.getItem("token");
  const message = document.getElementById("message");

  message.className = "message hidden";
  const params = new URLSearchParams();
  const filters = {
    startDate: document.getElementById("startDate").value,
    endDate: document.getElementById("endDate").value,
    productType: document.getElementById("productCategory").value,
    sortBy: document.getElementById("sortBy").value,
    gender: document.getElementById("genderFilter").value,
    status: document.getElementById("statusFilter").value,
  };
  Object.entries(filters).forEach(([key, value]) => {
    if (value) params.append(key, value);
  });

  try {
    const response = await fetch(
      `/api/admin/dashboard/salesOrderSummary?${params.toString()}`,
      {
        headers: { Authorization: `Bearer ${token}` },
      },
    );

    const result = await response.json();

    if (!response.ok || !result.success || !Array.isArray(result.data)) {
      showMessage(
        message,
        result.message || "Failed to load sales order details.",
        "error",
      );
      clearTable();
      return;
    }

    renderTable(result.data);
    updateStatCards(result.data);
  } catch (err) {
    console.log(err.message);
    showMessage(message, "Server error. Please try again.", "error");
    clearTable();
  }
}

// =============================================================
// TODO: Implement this function to render the table
// This function should:
// 1. Accept an array of rows as a parameter
// 2. Loop through the rows and generate HTML table rows
// 3. Dispaly the rows in the table body
// =============================================================
function renderTable(rows) {
  const tbody = document.getElementById("summaryTableBody");
  const countEl = document.getElementById("resultCount");
  countEl.textContent = `${rows.length} record${rows.length === 1 ? "" : "s"} found`;

  if (rows.length === 0) {
    tbody.innerHTML = `
      <tr>
        <td colspan="10" class="table-placeholder">
          <div class="placeholder-content">
            <div class="placeholder-icon">🔍</div>
            <p>No records match your filter criteria.</p>
          </div>
        </td>
      </tr>`;
    return;
  }

  const escapeHTML = (value) =>
    String(value == null ? "–" : value).replace(
      /[&<>"']/g,
      (character) =>
        ({
          "&": "&amp;",
          "<": "&lt;",
          ">": "&gt;",
          '"': "&quot;",
          "'": "&#39;",
        })[character],
    );
  const formatMoney = (value) => {
    const amount = Number(value);
    return Number.isFinite(amount) ? `S$${amount.toFixed(2)}` : "–";
  };

  tbody.innerHTML = rows
    .map((row) => {
      const statusClasses = {
        COMPLETED: "status-completed",
        PACKING: "status-packing",
        CANCELLED: "status-cancelled",
      };
      const statusClass = Object.prototype.hasOwnProperty.call(
        statusClasses,
        row.status,
      )
        ? statusClasses[row.status]
        : "";
      const orderDate = row.orderDatetime
        ? new Date(row.orderDatetime)
            .toDateString({
              day: "2-digit",
              month: "short",
              year: "numeric",
            })
            .split(" ")
            .slice(1)
            .join(" ")
        : "–";

      return `
      <tr>
        <td><strong>#${escapeHTML(row.orderId)}</strong></td>
        <td>${escapeHTML(orderDate)}</td>
        <td>${escapeHTML(row.customerName)}</td>
        <td>${row.gender === "M" ? "Male" : row.gender === "F" ? "Female" : "–"}</td>
        <td>${escapeHTML(row.productName)}</td>
        <td>
          <span class="status-badge" style="background:#e8f4fd;color:#1b6ca8;">
            ${escapeHTML(row.productType)}
          </span>
        </td>
        <td>${escapeHTML(row.quantity)}</td>
        <td>${formatMoney(row.unitPrice)}</td>
        <td><strong>${formatMoney(row.totalAmount)}</strong></td>
        <td>
          <span class="status-badge ${statusClass}">
            ${escapeHTML(row.status)}
          </span>
        </td>
      </tr>`;
    })
    .join("");
}

// =============================================================
// TODO: Implement this function to update the stat cards
// This function should:
// 1. Accept an array of rows as a parameter
// 2. Calculate the total orders, total revenue, total customers
//    and average order value
// 3. Display the values in the stat cards
// =============================================================
function updateStatCards(rows) {
  // TODO: Students to implement this function
  const completedRows = rows.filter((row) => row.status === "COMPLETED");
  const orderIds = [];
  const completedOrderIds = [];
  const customers = [];
  const totalRevenue = completedRows.reduce(
    (total, row) => total + (Number(row.totalAmount) || 0),
    0,
  );

  rows.forEach((row) => {
    const orderId = row.orderId != null ? row.orderId : row.id;
    const customerName = row.customerName || row.username;

    if (orderId != null && !orderIds.includes(orderId)) {
      orderIds.push(orderId);
    }

    if (customerName && !customers.includes(customerName)) {
      customers.push(customerName);
    }

    if (
      row.status === "COMPLETED" &&
      orderId != null &&
      !completedOrderIds.includes(orderId)
    ) {
      completedOrderIds.push(orderId);
    }
  });

  const totalOrders = orderIds.length;
  const completedOrders = completedOrderIds.length;
  const totalCustomers = customers.length;
  const averageOrderValue =
    completedOrders > 0 ? totalRevenue / completedOrders : 0;

  document.getElementById("statTotalOrders").textContent = totalOrders;
  document.getElementById("statTotalRevenue").textContent =
    `S$${totalRevenue.toFixed(2)}`;
  document.getElementById("statTotalCustomers").textContent = totalCustomers;
  document.getElementById("statAvgOrder").textContent =
    `S$${averageOrderValue.toFixed(2)}`;
}

function clearTable() {
  const tbody = document.getElementById("summaryTableBody");
  const countEl = document.getElementById("resultCount");
  countEl.textContent = "No data loaded";
  tbody.innerHTML = `
    <tr>
      <td colspan="10" class="table-placeholder">
        <div class="placeholder-content">
          <div class="placeholder-icon">📊</div>
          <p>Use the filters above and click <strong>Search</strong> to load data.</p>
        </div>
      </td>
    </tr>`;

  // Reset stat cards
  [
    "statTotalOrders",
    "statTotalRevenue",
    "statTotalCustomers",
    "statAvgOrder",
  ].forEach((id) => {
    document.getElementById(id).textContent = "–";
  });
}

function resetFilters() {
  const today = new Date();
  const sixMonthsAgo = new Date();
  sixMonthsAgo.setMonth(today.getMonth() - 6);

  document.getElementById("startDate").value = formatDate(sixMonthsAgo);
  document.getElementById("endDate").value = formatDate(today);
  document.getElementById("productCategory").value = "";
  document.getElementById("sortBy").value = "order_date";
  document.getElementById("genderFilter").value = "";
  document.getElementById("statusFilter").value = "";

  clearTable();
  document.getElementById("message").className = "message hidden";
}

function exportCSV() {
  const table = document.getElementById("summaryTable");
  const headers = table.querySelectorAll("thead th");
  const rows = table.querySelectorAll("tbody tr");

  let csv = "";
  let exportedRows = 0;

  // Add headers
  for (let i = 0; i < headers.length; i++) {
    if (i > 0) csv += ",";
    csv += headers[i].textContent.trim();
  }

  // Add data from rows
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (
      row.classList.contains("loading-row") ||
      row.querySelector(".table-placeholder")
    ) {
      continue;
    }

    // Add data from singular row
    const cells = row.querySelectorAll("td");
    let csvRow = "";
    for (let i = 0; i < cells.length; i++) {
      if (i > 0) csvRow += ",";
      let value = cells[i].textContent.trim();
      //First cell/column is order id. Trim the # from order id
      if (i === 0) value = value.replace(/^#/, "");
      csvRow += value;
    }

    csv += `\r\n${csvRow}`;
    exportedRows++;
  }

  if (exportedRows === 0) {
    showMessage(
      document.getElementById("message"),
      "No data to export. Please search first.",
      "error",
    );
    return;
  }

  const link = document.createElement("a");
  link.href = `data:text/csv;charset=utf-8,${encodeURIComponent(`\uFEFF${csv}`)}`;
  link.download = `sales-order-summary-${formatDate(new Date())}.csv`;
  document.body.appendChild(link);
  link.click();
  link.remove();
}

function showMessage(el, msg, type) {
  el.textContent = msg;
  el.className = `message ${type}`;
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}
