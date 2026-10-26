# CHAPTER 3: SYSTEM ANALYSIS AND DESIGN

**Project Title:** TindaTrack v2 — Smart POS, Tingi Inventory & Utang Ledger System  
**System Type:** Offline-First Mobile & Tablet Retail Application (Flutter + SQLite)  
**Target Users:** Philippine Sari-Sari Store Owners, Cashiers, and Neighborhood Patrons  
**Design Methodology:** Entity-Control-Boundary (ECB) Robustness Analysis & Material 3 UI

---

> [!TIP]
> **How to Use This Document**  
> This specification is written to be **human-readable** and **diagram-ready**. Every diagram includes:
> 1. A live **Mermaid code block** (renders automatically in Markdown viewers).
> 2. A **Step-by-Step Drawing Guide** (exact instructions, colors, and shapes for **Draw.io**, **Lucidchart**, **StarUML**, or **Canva**).
> 3. Standardized **User Action vs. System Reaction** tables for use case flows.

---

## 3.1 Use Case Modeling (Functions of the System)

### 3.1.1 System Overview & Real-World Context
In a traditional Philippine *sari-sari store*, transactions happen fast, change must be calculated on the fly, items are frequently sold in individual retail pieces (*tingi*), and loyal neighbors buy goods on credit (*utang*). 

**TindaTrack v2** automates these specific cultural workflows through 4 core modules:
1. **Cashier / POS Module:** Rapid barcode scanning, unbarcoded ad-hoc item sales ("Ice Candy", "Yelo"), automatic discount calculations, and cash change computation.
2. **Tingi & Inventory Module:** Unpacks bulk parent packages (e.g., 1 Box of 30 coffee sachets) into retail child units with atomic stock updates, tracking low stock and expiration dates.
3. **Customer Credit (*Utang*) Module:** Digital credit ledger recording itemized charges, partial/full cash payments, and running debt balances.
4. **Dashboard & Analytics Module:** Live gross sales, profit margins, critical inventory warnings, and Philippine calendar seasonal recommendations (e.g., Undas, Summer, Payday).

---

### 3.1.2 Identification of System Actors

| Actor Name | Visual Icon / Symbol | Actor Type | Role & Daily Responsibilities in the Store |
| :--- | :---: | :--- | :--- |
| **Store Owner / Cashier** | 👤 *Stick Figure* | **Primary Human Actor** | Operates the mobile device: scans products, enters quick items, collects cash, grants store credit, unpacks bulk goods, and audits reports. |
| **Customer / Suki** | 👥 *Stick Figure* | **Secondary Human Actor** | Neighborhood shopper who purchases items with cash or requests store credit (*utang*), receiving verbal/digital receipts. |
| **Camera Barcode Scanner** | 📷 *Box / Sensor* | **Hardware Subsystem** | Mobile device camera using `mobile_scanner` to detect EAN-13, UPC, and QR codes instantly. |
| **Local SQLite Engine** | 🗄️ *Database Cylinder* | **Internal System Boundary** | Embedded local database ensuring 100% offline persistence, instant data access, and transactional integrity. |

---

### 3.1.3 Master Use Case Diagram

```mermaid
flowchart LR
    Cashier(("👤 Store Cashier"))

    subgraph SystemBoundary["  TindaTrack v2 System Boundary  "]
        subgraph Sub_POS["1. POS & Cashier Module"]
            UC01(["UC-01: Process Cash Sale"])
            UC02(["UC-02: Process Utang Sale"])
            UC03(["UC-03: Add Quick Item"])
            UC04(["UC-04: Apply Discount"])
            UC05(["UC-05: Void Transaction"])
        end

        subgraph Sub_INV["2. Inventory & Tingi Module"]
            UC06(["UC-06: Manage Inventory Catalog"])
            UC07(["UC-07: Unpack Bulk to Tingi"])
            UC08(["UC-08: Log Stock Adjustment"])
        end

        subgraph Sub_UTANG["3. Customer Utang Module"]
            UC09(["UC-09: Manage Customer Profile"])
            UC10(["UC-10: Settle Utang Payment"])
        end

        subgraph Sub_DASH["4. Analytics & Reports Module"]
            UC11(["UC-11: View Dashboard & Alerts"])
            UC12(["UC-12: Export CSV Reports"])
        end
    end

    %% Primary Actor Relationships
    Cashier --> UC01
    Cashier --> UC02
    Cashier --> UC03
    Cashier --> UC05
    Cashier --> UC06
    Cashier --> UC07
    Cashier --> UC08
    Cashier --> UC09
    Cashier --> UC10
    Cashier --> UC11
    Cashier --> UC12

    %% Includes and Extends
    UC01 -.->|<<include>>| UC04
    UC02 -.->|<<include>>| UC09
    UC07 -.->|<<include>>| UC08
    UC05 -.->|<<extend>>| UC01
    UC05 -.->|<<extend>>| UC02
```

---

### 🎨 How to Draw the Master Use Case Diagram in Draw.io / StarUML

Follow these 5 simple steps to recreate this diagram in any visual tool:

```
+---------------------------------------------------------------------------------------------------+
| DRAW.IO / LUCIDCHART CANVAS LAYOUT GUIDE                                                          |
|                                                                                                   |
|  [STICK FIGURE]             +----------------- SYSTEM BOUNDARY RECTANGLE ----------------------+  |
|  "Store Cashier"            |                                                                  |  |
|         \                   |   [ POS MODULE BOX ]                [ INVENTORY MODULE BOX ]     |  |
|          \--------------->  |   ( UC-01: Cash Sale ) <-\          ( UC-06: Manage Inventory )  |  |
|           \                 |      |                    \                                      |  |
|            \                |      v <<include>>         \ <<extend>>                          |  |
|             \               |   ( UC-04: Discount )    ( UC-05: Void Sale )                    |  |
|              \              |                                                                  |  |
|               \             |   ( UC-02: Utang Sale )             ( UC-07: Unpack Tingi )      |  |
|                \            |      |                                 | <<include>>             |  |
|                 \           |      v <<include>>                     v                         |  |
|                  \--------> |   ( UC-09: Customer Profile ) <---  ( UC-08: Log Restock )       |  |
|                             |                                                                  |  |
|                             |   [ UTANG MODULE BOX ]              [ ANALYTICS MODULE BOX ]     |  |
|                             |   ( UC-10: Settle Debt Payment )    ( UC-11: View Dashboard )   |  |
|                             |                                     ( UC-12: Export Reports )    |  |
|                             +------------------------------------------------------------------+  |
+---------------------------------------------------------------------------------------------------+
```

* **Step 1 (Actor):** Place a **Stick Figure** on the left margin labeled **Store Owner / Cashier**.
* **Step 2 (Boundary Box):** Draw a large vertical rounded rectangle in the center. Title it: **"TindaTrack v2 System"**.
* **Step 3 (Use Case Ovals):** Place standard **horizontal ovals** inside the boundary grouped by color:
  * **POS Ovals (Light Blue #E0F2FE):** Cash Sale, Utang Sale, Quick Item, Discount, Void.
  * **Inventory Ovals (Light Amber #FEF3C7):** Manage Catalog, Unpack Tingi, Stock Adjustment.
  * **Utang Ovals (Light Rose #FFE4E6):** Customer Profile, Settle Debt Payment.
  * **Dashboard Ovals (Light Green #DCFCE7):** View Dashboard, Export Reports.
* **Step 4 (Solid Association Lines):** Draw straight solid lines with arrows from the **Cashier** to each primary use case oval.
* **Step 5 (Dashed Dependency Lines):**
  * Draw a dashed arrow with label `<<include>>` from **Process Cash Sale** to **Apply Discount**.
  * Draw a dashed arrow with label `<<include>>` from **Process Utang Sale** to **Manage Customer Profile**.
  * Draw a dashed arrow with label `<<include>>` from **Unpack Tingi** to **Log Stock Adjustment**.
  * Draw a dashed arrow with label `<<extend>>` from **Void Transaction** to **Process Cash Sale**.

---

### 3.1.4 Master Use Case Catalog

| UC ID | Use Case Name | Subsystem | Trigger Event | Priority | Business Benefit |
| :---: | :--- | :--- | :--- | :---: | :--- |
| **UC-01** | Process Cash Sale | POS / Checkout | Customer presents cash at counter | **P0** (Must) | Eliminates mental math; guarantees correct change. |
| **UC-02** | Process Utang Sale | POS / Utang | Customer requests credit (*"palista"*) | **P0** (Must) | Replaces paper notebooks with digital debt ledger. |
| **UC-03** | Add Quick Item | POS / Checkout | Customer buys unbarcoded loose goods | **P0** (Must) | Allows selling ice candy, eggs, or snacks instantly. |
| **UC-04** | Apply Discount | POS / Checkout | Senior/PWD ID shown or promo applied | **P1** (Should) | Complies with Philippine RA 9994 senior laws. |
| **UC-05** | Void Transaction | POS / History | Cashier rings wrong item or cancels | **P0** (Must) | Restores stock counts automatically; logs audit. |
| **UC-06** | Manage Inventory | Inventory | Store restocks or alters retail prices | **P0** (Must) | Real-time catalog of products, barcodes, and costs. |
| **UC-07** | Unpack Bulk to Tingi | Inventory / Tingi | Box/mother pack opened for single sales | **P0** (Must) | Converts 1 parent box into 24-30 retail sachets. |
| **UC-08** | Log Stock Adjustment | Inventory | Goods damaged, expired, or counted | **P1** (Should) | Prevents inventory leakage and tracks spoilage. |
| **UC-09** | Manage Customer Profile | Customer / Utang | New neighbor opens a credit account | **P1** (Should) | Maintains phone numbers and running debt balances. |
| **UC-10** | Settle Utang Payment | Customer / Utang | Debtor makes partial or full payment | **P0** (Must) | Instantly subtracts debt and logs audit history. |
| **UC-11** | View Dashboard & Alerts | Business Intel | Store owner reviews daily operations | **P1** (Should) | Displays today's net profit and expiring items. |
| **UC-12** | Export CSV Reports | Reports / Data | End-of-month accounting or backup | **P2** (Could) | Exports clean Excel spreadsheets to phone storage. |

---

## 3.2 Use Case Documentation (Detailed Specifications)

Each specification is structured in a clear **Actor Action vs. System Reaction** format for high readability during project defense and team review.

---

### UC-01: Process Retail Sale via Cash Tender
* **Use Case ID:** `UC-01`
* **Module:** Point-of-Sale (POS) & Cashiering
* **Primary Actor:** Store Owner / Cashier
* **Preconditions:** Store app is open on the Cashier screen (`ScannerScreen`); goods are in stock.
* **Postconditions (Success):** SQLite database records sale; inventory quantities decrease; change is computed; digital receipt appears; cart clears.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | Cashier aims camera scanner at product barcode or selects item from quick picker. | Beeps and vibrates; adds item to cart; increments line quantity and subtotal. |
| **2** | Cashier reviews items on the bottom cart drawer and taps **"Proceed to Checkout"**. | Displays `CheckoutSheet` showing Grand Total (e.g., ₱115.00). |
| **3** | Cashier taps a cash denomination chip (e.g., `[ ₱200 ]`) or types cash tendered. | Instantly calculates and displays Change to Return: `₱200 - ₱115 = ₱85.00`. |
| **4** | Cashier hands change to customer and taps **"Complete Sale (Cash)"**. | Executes atomic transaction: saves sale rows, decrements item stock, logs stock movement. |
| **5** | Cashier views receipt or taps **"New Sale"**. | Displays thermal receipt dialog; clears cart; reactivates camera scanner. |

* **Alternative Flow (Ad-Hoc Item):** At Step 1, cashier taps `+ Quick Item` to add an unbarcoded item (₱10 Ice Candy). System adds line without checking catalog stock.
* **Exception Flow (Insufficient Cash):** At Step 3, cashier inputs ₱100 for a ₱115 bill. System highlights underpayment in red and disables the complete button.

---

### UC-02: Process Sale on Credit (Charge to Utang)
* **Use Case ID:** `UC-02`
* **Module:** POS & Customer Credit
* **Primary Actor:** Store Owner / Cashier
* **Preconditions:** Cart contains at least 1 item; customer is registered in system.
* **Postconditions (Success):** Sale is marked as credit; customer's `total_debt` increases by sale amount; a `'charge'` row is saved in `debt_logs`; inventory decrements.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | Cashier rings up items in cart and taps **"Proceed to Checkout"**. | Opens `CheckoutSheet` with total due. |
| **2** | Cashier selects payment mode: **"Charge to Utang"**. | Shows customer selection field; hides cash denomination keypad. |
| **3** | Cashier taps customer selector and picks customer (e.g., *"Aling Nena"*). | Displays Aling Nena's current debt (₱335.00) and new projected debt (₱450.00). |
| **4** | Cashier taps **"Confirm Utang Charge"**. | Commits transaction: records sale, adds ₱115 to `customers.total_debt`, writes charge to `debt_logs`. |
| **5** | Cashier reviews the digital credit slip. | Displays receipt annotated with *"Payment: UTANG"* and updated remaining balance. |

* **Alternative Flow (Unregistered Debtor):** At Step 3, cashier taps `+ New Customer`, enters name and mobile number. System saves profile and immediately selects them.

---

### UC-03: Add Ad-Hoc Quick Item to Cart
* **Use Case ID:** `UC-03`
* **Module:** Point-of-Sale (POS)
* **Primary Actor:** Cashier
* **Preconditions:** Cashier is on `ScannerScreen`.
* **Postconditions:** A custom item line with custom label and price is added to active cart without requiring catalog registration.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | Cashier taps the floating **"+ Quick Item"** button on POS screen. | Opens `QuickItemSheet` with preset price chips (₱1, ₱5, ₱10, ₱20) and text field. |
| **2** | Cashier types custom name (e.g., *"Yelo"*) and selects price chip `₱5.00`. | Validates input; sets quantity to 1. |
| **3** | Cashier taps **"Add to Cart"**. | Inserts transient quick line to `CartProvider`; updates total due; closes sheet. |

---

### UC-04: Apply Statutory & Custom Discounts
* **Use Case ID:** `UC-04`
* **Module:** Point-of-Sale (POS)
* **Primary Actor:** Cashier
* **Preconditions:** Cart has items totaling > ₱0.00 in checkout modal.
* **Postconditions:** Net payable total decreases; discount is recorded in sales record for tax/audit compliance.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | On `CheckoutSheet`, cashier expands the **"Discount / Promo"** panel. | Displays discount options: *None*, *Senior/PWD (5% Grocery)*, *Custom ₱*, *Custom %*. |
| **2** | Cashier taps **"Senior / PWD"**. | Computes 5% discount on eligible grocery items; renders discount deduction row. |
| **3** | Cashier views updated Net Total. | Dynamically updates Grand Total and re-calculates required cash tender chips. |

---

### UC-05: Void Transaction with Automated Inventory Rollback
* **Use Case ID:** `UC-05`
* **Module:** Sales History & Audit
* **Primary Actor:** Store Owner
* **Preconditions:** Transaction was committed previously; transaction has not already been voided.
* **Postconditions:** Transaction marked `voided = 1`; item quantities restored in catalog; compensating `stock_movements` logged; if utang, debt is refunded.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | Owner opens the **Sales** tab (`SalesHistoryScreen`). | Displays chronological list of transactions with date and total. |
| **2** | Owner taps on the errant transaction to inspect lines. | Opens `ReceiptDialog` showing all purchased items. |
| **3** | Owner taps red button: **"Void This Transaction"**. | Prompts confirmation: *"Are you sure? Stock will be restored to inventory."* |
| **4** | Owner taps **"Confirm Void"**. | Sets `voided = 1` in SQLite; increments stock for all catalog items; reverses customer debt if on credit. |
| **5** | Owner views refreshed transaction list. | Transaction shows a strikethrough with a red **"VOIDED"** badge; stock is restored. |

---

### UC-06: Manage Inventory Catalog (CRUD)
* **Use Case ID:** `UC-06`
* **Module:** Inventory Management
* **Primary Actor:** Store Owner
* **Preconditions:** Owner is on `InventoryScreen`.
* **Postconditions:** Product saved, edited, or archived in SQLite `items` table.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | Owner taps the **"+ Add Product"** floating action button. | Opens `AddItemScreen` form. |
| **2** | Owner scans barcode or types product name, category, retail price, cost price, stock, and expiration date. | Validates fields in real time; warns if cost price is higher than retail price. |
| **3** | Owner taps **"Save Product"**. | Writes record to SQLite `items`; logs initial stock movement; returns to catalog list. |

---

### UC-07: Unpack Bulk Item to Retail Tingi Units
* **Use Case ID:** `UC-07`
* **Module:** Inventory & Tingi Management
* **Primary Actor:** Store Owner
* **Preconditions:** Parent bulk item has quantity >= 1 (e.g., 1 Box of 30); child retail item is linked.
* **Postconditions:** Parent bulk stock decreases by 1 box; retail child stock increases by 30 pieces; audit movements logged.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | In `InventoryScreen`, owner taps the **"✂️ Unpack Tingi"** button next to a bulk item. | Opens `UnpackTingiDialog` showing parent item, retail piece name, and conversion ratio (1 box = 30 pcs). |
| **2** | Owner sets number of bulk units to unpack (e.g., `1`). | Calculates preview: *Bulk Stock: 4 -> 3 boxes (-1) \| Retail Stock: 12 -> 42 pcs (+30)*. |
| **3** | Owner taps **"Confirm Unpack"**. | Atomically updates both items in SQLite; writes 2 rows to `stock_movements` (reason: `'Tingi Unpack'`). |
| **4** | Owner views inventory list. | Shows updated box count and newly replenished retail piece count. |

---

### UC-08: Log Stock Replenishment & Shrinkage Adjustments
* **Use Case ID:** `UC-08`
* **Module:** Inventory Management
* **Primary Actor:** Store Owner
* **Preconditions:** Item exists in store catalog.
* **Postconditions:** Item quantity updated; movement reason (`'Restock'`, `'Damage'`, `'Spoilage'`) logged in `stock_movements`.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | Owner taps an item card and selects **"Adjust Stock"** or scans barcode in restock mode. | Opens stock adjustment dialog. |
| **2** | Owner inputs quantity change (e.g., `+24` for wholesale restock or `-2` for spoilage/breakage). | Computes new total inventory. |
| **3** | Owner selects reason: *Wholesale Restock*, *Spoilage / Damaged*, or *Inventory Count*. | Enables submit button. |
| **4** | Owner taps **"Save Adjustment"**. | Updates `items.quantity` and logs audit entry in `stock_movements`. |

---

### UC-09: Register and Manage Customer Profiles
* **Use Case ID:** `UC-09`
* **Module:** Customer Credit (Utang)
* **Primary Actor:** Cashier / Store Owner
* **Preconditions:** Cashier is on `CustomersScreen`.
* **Postconditions:** New customer record stored in SQLite `customers` table with `total_debt = 0.0`.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | Cashier taps **"+ New Customer"** button on the Utang screen. | Opens `CustomerFormDialog`. |
| **2** | Cashier enters Full Name (e.g., *"Mang Kanor"*) and Phone Number. | Validates non-empty name. |
| **3** | Cashier taps **"Save Customer"**. | Inserts record into `customers`; updates customer directory. |

---

### UC-10: Record Utang Debt Settlement Payment
* **Use Case ID:** `UC-10`
* **Module:** Customer Credit (Utang)
* **Primary Actor:** Cashier
* **Preconditions:** Customer has an active outstanding balance (`total_debt > 0.0`).
* **Postconditions:** Customer's `total_debt` is reduced by payment amount; `'payment'` row written to `debt_logs`.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | Cashier opens **Utang** tab and taps on the customer's name (e.g., *"Aling Nena"*). | Opens `CustomerLedgerScreen` displaying debt balance (₱450.00) and chronological charge history. |
| **2** | Cashier taps green button: **"Record Payment"**. | Opens payment dialog with options: *Full Settlement (₱450)* or *Custom Partial Amount*. |
| **3** | Cashier enters payment amount (e.g., `₱200.00`) and optional note (e.g., *"Partial bayad sa sweldo"*). | Calculates remaining balance after payment (`₱250.00`). |
| **4** | Cashier taps **"Confirm Payment"**. | Decrements `customers.total_debt`; appends payment row in `debt_logs`. |
| **5** | Cashier views updated ledger. | Ledger displays new payment entry in green; customer balance updates to ₱250.00. |

---

### UC-11: Monitor Store Performance KPIs & Inventory Alerts
* **Use Case ID:** `UC-11`
* **Module:** Business Intelligence & Dashboard
* **Primary Actor:** Store Owner
* **Preconditions:** System contains sales and item records.
* **Postconditions:** Live performance metrics and critical alerts rendered on screen.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | Owner opens the **Dashboard** tab (`DashboardScreen`). | Executes queries across SQLite tables in parallel. |
| **2** | Owner reviews KPI summary cards. | Renders Gross Sales Today, Estimated Profit (₱), Order Count, and Total Store Utang Collectibles. |
| **3** | Owner reviews the **Critical Alerts** carousel. | Highlights items with zero/low stock and items expiring within 7 days. |
| **4** | Owner reviews **Seasonal Insights**. | Displays context-based suggestions (e.g., *"October: Undas Season — stock up on candles, matches, and instant coffee"*). |

---

### UC-12: Export Sales & Inventory CSV Reports
* **Use Case ID:** `UC-12`
* **Module:** Reporting & Data Portability
* **Primary Actor:** Store Owner
* **Preconditions:** Store has inventory and sales recorded.
* **Postconditions:** Formatted CSV file created in temporary directory and shared via Android/iOS share sheet.

#### Interaction Flow (Step-by-Step):
| Step | Cashier Action (User) | System Reaction (TindaTrack v2) |
| :---: | :--- | :--- |
| **1** | Owner navigates to `SettingsScreen` or `SalesHistoryScreen`. | Renders export action buttons. |
| **2** | Owner taps **"Export Inventory to CSV"** or **"Export Sales History"**. | Reads SQLite records; resolves human-readable category names; formats rows with comma escaping. |
| **3** | Owner selects destination in device share sheet. | Launches native share modal (save to Files, Google Drive, or send via Messenger). |

---

## 3.3 Analysis Level Class Diagram

### 3.3.1 The 3-Tier ECB Pattern Explained
In software analysis, classes are divided into 3 distinct responsibilities:
1. **Boundary Classes (`<<boundary>>`):** The screens, sheets, and dialogs that the cashier touches.
2. **Control Classes (`<<control>>`):** The logic managers, state providers, and repositories that execute business calculations and database transactions.
3. **Entity Classes (`<<entity>>`):** The persistent data structures stored in the SQLite database.

---

### 3.3.2 Analysis-Level Class Diagram (Mermaid)

```mermaid
classDiagram
    %% BOUNDARY CLASSES (UI Presentation)
    class ScannerScreen {
        <<boundary>>
        +renderCameraFeed()
        +onBarcodeScanned(code)
        +onQuickItemPressed()
        +onCheckoutPressed()
    }

    class CheckoutSheet {
        <<boundary>>
        +displayTotalDue(total)
        +selectDiscount(type)
        +inputCashTendered(amount)
        +toggleUtangMode(enabled)
        +submitCheckout()
    }

    class InventoryScreen {
        <<boundary>>
        +renderItemList(categoryFilter)
        +openAddProductModal()
        +openTingiUnpackModal(item)
    }

    class CustomerLedgerScreen {
        <<boundary>>
        +renderCustomerSummary(customer)
        +renderTransactionHistory(logs)
        +openPaymentModal()
    }

    class DashboardScreen {
        <<boundary>>
        +renderKPIStats(sales, profit, debt)
        +renderExpiryAlerts(items)
        +renderLowStockAlerts(items)
    }

    class ReceiptDialog {
        <<boundary>>
        +renderMonospaceReceipt(tx)
        +triggerVoidSale(txId)
    }

    %% CONTROL CLASSES (Business Logic & State)
    class CartProvider {
        <<control>>
        -items: Map~String, CartItem~
        +subtotal: double
        +totalQuantity: int
        +addItem(item)
        +addQuickItem(label, price)
        +incrementQuantity(key)
        +decrementQuantity(key)
        +clearCart()
    }

    class SalesRepository {
        <<control>>
        +processCheckout(lines, tendered, discount, customerId, isDebt): CheckoutResult
        +voidTransaction(transactionId): boolean
        +getTransactionDetails(transactionId): List~TransactionLine~
    }

    class ItemRepository {
        <<control>>
        +getAllItems(): List~Item~
        +saveItem(item)
        +unpackTingi(bulkItemId, retailItemId, unitsToUnpack): boolean
        +restockItem(itemId, qty, cost)
    }

    class CustomerController {
        <<control>>
        +getCustomersWithDebt(): List~Customer~
        +recordPayment(customerId, amount, note)
        +getCustomerDebtLogs(customerId): List~DebtLog~
    }

    class AnalyticsController {
        <<control>>
        +getTodayMetrics(): DashboardSummary
        +getSeasonalRecommendations(month): List~SeasonalRecommendation~
        +getLowStockItems(): List~Item~
        +getExpiringItems(): List~Item~
    }

    %% ENTITY CLASSES (Data Models)
    class Item {
        <<entity>>
        +id: String
        +name: String
        +categoryId: String
        +price: double
        +costPrice: double
        +quantity: int
        +barcode: String
        +expirationDate: String
        +parentItemId: String
        +piecesPerUnit: int
        +isLowStock: boolean
        +isExpired: boolean
        +isTingi: boolean
    }

    class CartItem {
        <<entity>>
        +item: Item
        +quickLabel: String
        +quickPrice: double
        +quantity: int
        +displayName: String
        +unitPrice: double
        +totalPrice: double
    }

    class SaleTransaction {
        <<entity>>
        +id: String
        +transactionId: String
        +itemId: String
        +quickLabel: String
        +quantitySold: int
        +totalPrice: double
        +costTotal: double
        +discountAmount: double
        +soldAt: String
        +voided: int
    }

    class Customer {
        <<entity>>
        +id: String
        +name: String
        +phone: String
        +totalDebt: double
        +createdAt: String
    }

    class DebtLog {
        <<entity>>
        +id: String
        +customerId: String
        +transactionId: String
        +amount: double
        +type: String
        +date: String
        +note: String
    }

    class StockMovement {
        <<entity>>
        +id: String
        +itemId: String
        +qtyChange: int
        +costPerUnit: double
        +date: String
        +reason: String
    }

    %% Boundary to Control connections
    ScannerScreen ..> CartProvider : modifies
    ScannerScreen ..> SalesRepository : initiates checkout
    CheckoutSheet ..> SalesRepository : executes sale
    CheckoutSheet ..> CustomerController : selects debtor
    InventoryScreen ..> ItemRepository : manages stock
    CustomerLedgerScreen ..> CustomerController : reads / pays debt
    DashboardScreen ..> AnalyticsController : reads metrics
    ReceiptDialog ..> SalesRepository : voids sale

    %% Control to Entity connections
    CartProvider "1" o-- "*" CartItem : contains
    CartItem "*" o-- "0..1" Item : references
    Item "0..1" --> "1" Item : parent bulk pack
    SalesRepository ..> SaleTransaction : creates / voids
    SalesRepository ..> StockMovement : logs inventory
    SalesRepository ..> DebtLog : creates utang charges
    ItemRepository ..> Item : reads / writes
    CustomerController ..> Customer : updates balance
    CustomerController ..> DebtLog : appends payment
```

---

### 🎨 How to Draw the Analysis Class Diagram in Draw.io / StarUML

Use this visual blueprint to arrange and color-code your boxes:

```
+----------------------------------------------------------------------------------------------------+
| DRAW.IO CLASS DIAGRAM BLUEPRINT (3-TIER SWIMLANE LAYOUT)                                           |
|                                                                                                    |
|  TOP TIER: BOUNDARY CLASSES (Light Blue Fill: #E0F2FE | Border: #0284C7)                           |
|  +--------------------+  +--------------------+  +--------------------+  +---------------------+   |
|  |   ScannerScreen    |  |   CheckoutSheet    |  |  InventoryScreen   |  | CustomerLedgerView  |   |
|  +--------------------+  +--------------------+  +--------------------+  +---------------------+   |
|            |                       |                       |                        |              |
|            v (dashed arrow ..>)    v (dashed arrow ..>)    v (dashed arrow ..>)     v              |
|                                                                                                    |
|  MIDDLE TIER: CONTROL CLASSES (Light Amber Fill: #FEF3C7 | Border: #D97706)                        |
|  +--------------------+  +--------------------+  +--------------------+  +---------------------+   |
|  |    CartProvider    |  |  SalesRepository   |  |   ItemRepository   |  | CustomerController  |   |
|  +--------------------+  +--------------------+  +--------------------+  +---------------------+   |
|            |                       |                       |                        |              |
|            v (solid diamond o--)   v                       v                        v              |
|                                                                                                    |
|  BOTTOM TIER: ENTITY CLASSES (Light Green Fill: #DCFCE7 | Border: #16A34A)                         |
|  +----------+ +-----------+ +------------------+ +---------------+ +-----------+ +-------------+   |
|  | CartItem | |   Item    | | SaleTransaction  | | StockMovement | | Customer  | |   DebtLog   |   |
|  +----------+ +-----------+ +------------------+ +---------------+ +-----------+ +-------------+   |
+----------------------------------------------------------------------------------------------------+
```

#### Step-by-Step Connector Table:
| Source Class | Target Class | Arrow Style in Draw.io | Multiplicity | Meaning |
| :--- | :--- | :---: | :---: | :--- |
| `ScannerScreen` | `CartProvider` | Dashed Arrow (`-->`) | — | Screen pushes scanned items to cart. |
| `CheckoutSheet` | `SalesRepository` | Dashed Arrow (`-->`) | — | Modal triggers checkout execution. |
| `CartProvider` | `CartItem` | Aggregation (`o--`) | `1` to `*` | 1 Cart contains multiple line items. |
| `CartItem` | `Item` | Aggregation (`o--`) | `*` to `0..1` | Cart line wraps catalog item (or null if quick item). |
| `Item` (Child) | `Item` (Parent) | Solid Arrow (`-->`) | `0..1` to `1` | Retail piece links to parent bulk packaging. |
| `SalesRepository`| `SaleTransaction`| Dashed Arrow (`-->`) | — | Repository commits atomic sales rows. |
| `SalesRepository`| `StockMovement` | Dashed Arrow (`-->`) | — | Repository logs physical stock deductions. |
| `SalesRepository`| `DebtLog` | Dashed Arrow (`-->`) | — | Repository records credit charge if sale is utang. |
| `CustomerController`| `DebtLog` | Dashed Arrow (`-->`) | — | Controller appends settlement payments. |
| `CustomerController`| `Customer` | Solid Arrow (`-->`) | `1` to `*` | Controller recalculates net debtor balance. |

---

## 3.4 User Interface Prototype

### 3.4.1 Design System & Material 3 Styling Specs
* **Primary Color (Emerald Teal):** `#00695C` (Light) / `#80CBC4` (Dark) — Main buttons, AppBars, positive actions.
* **Secondary Color (Amber Tingi):** `#F59E0B` — Highlights tingi conversions, low stock badges, and warnings.
* **Danger Color (Coral Debt):** `#E11D48` — Overdue utang balances, expired item tags, and void buttons.
* **Background Surfaces:** `#F8FAFC` (Clean Light) and `#0F172A` (Deep Slate Dark).
* **Typography:** `Inter` / `Roboto` (Medium 14sp for body text; Bold 22sp for totals; Monospace 12sp for receipts).
* **Touch Target Standard:** Minimum 48 × 48 dp for all touch elements to support one-handed, rapid cashier operation.

---

### 3.4.2 Screen Wireframes & UI Prototypes

#### Screen 1: Point-of-Sale (POS) & Live Scanner (`ScannerScreen`)
```
+-------------------------------------------------------+
| [=] TindaTrack POS                  [⚡ Flash] [⚙️]   |
+-------------------------------------------------------+
|  +-------------------------------------------------+  |
|  |               LIVE CAMERA SCANNER               |  |
|  |           [     Scanning Reticle     ]          |  |
|  |         Align product barcode in center         |  |
|  +-------------------------------------------------+  |
|  [ ⌨️ Enter Barcode Manually ]   [ 🔍 Catalog Picker ]  |
+-------------------------------------------------------+
| CURRENT CART (3 Items)                     [Clear All]|
|                                                       |
| 1. Coca-Cola 1.5L                          ₱ 75.00    |
|    [-]  1  [+]  @ ₱75.00                              |
|                                                       |
| 2. Lucky Me! Pancit Canton (Calamansi)     ₱ 30.00    |
|    [-]  2  [+]  @ ₱15.00                              |
|                                                       |
| 3. [⚡ Quick] Ice Candy (Mango)             ₱ 10.00    |
|    [-]  2  [+]  @ ₱5.00                   [Delete]    |
+-------------------------------------------------------+
|  [ + Add Quick / Ad-Hoc Item ]                        |
|                                                       |
|  TOTAL DUE: ₱ 115.00                                  |
|  +-------------------------------------------------+  |
|  |       >>>   PROCEED TO CHECKOUT (₱115)   <<<    |  |
|  +-------------------------------------------------+  |
|  [Dashboard]  [Inventory]  [*CASHIER*]  [Sales] [Utang]|
+-------------------------------------------------------+
```

* **How to Draw in Figma/Canva:**
  1. Top 35% height: Dark slate viewfinder with a thin green dashed rectangle in the center.
  2. Middle 45% height: Card list displaying cart items with `-` and `+` square stepper buttons.
  3. Bottom 20% height: Floating green pill button (`#00695C`) spanning full width with white bold text.

---

#### Screen 2: Checkout, Tender & Utang Sheet (`CheckoutSheet`)
```
+-------------------------------------------------------+
|                       CHECKOUT                        |
|                      3 items in cart                  |
+-------------------------------------------------------+
|  TOTAL AMOUNT DUE:                                    |
|  +-------------------------------------------------+  |
|  |                   ₱ 115.00                      |  |
|  +-------------------------------------------------+  |
|                                                       |
|  DISCOUNT:                                            |
|  (•) None   ( ) Senior/PWD (5%)   ( ) Custom ₱        |
|                                                       |
|  PAYMENT METHOD:                                      |
|  [• CASH TENDER ]           [  CHARGE TO UTANG ]      |
|                                                       |
|  CASH TENDERED:                                       |
|  +-------------------------------------------------+  |
|  |  ₱ 200.00                                       |  |
|  +-------------------------------------------------+  |
|  RAPID CASH SHORTCUTS:                                |
|  [ Exact ₱115 ]  [ ₱120 ]  [ ₱150 ]  [ ₱200 ] [ ₱500 ]|
|                                                       |
|  CHANGE TO RETURN:                                    |
|  +-------------------------------------------------+  |
|  |                   ₱ 85.00                       |  |
|  +-------------------------------------------------+  |
|                                                       |
|  +-------------------------------------------------+  |
|  |        ✓ COMPLETE SALE & GENERATE RECEIPT        |  |
|  +-------------------------------------------------+  |
+-------------------------------------------------------+
```

* **How to Draw in Figma/Canva:**
  1. Header: Rounded top bottom sheet modal.
  2. Amount Box: Large emerald green container with white 28sp font: `₱ 115.00`.
  3. Cash Shortcuts: Row of 5 light grey rounded pill chips for rapid one-touch tender input.
  4. Return Change Box: High-contrast amber card with bold label: `₱ 85.00`.

---

#### Screen 3: Smart Inventory & Tingi Unpacking Interface (`InventoryScreen`)
```
+-------------------------------------------------------+
|  Inventory Catalog                        [+ Add Item]|
|  [ 🔍 Search product name or barcode...            ]  |
|                                                       |
|  [ All (48) ] [ Beverages ] [ Snacks ] [✨Tingi Units] |
+-------------------------------------------------------+
|  PRODUCT CATALOG                                      |
|                                                       |
|  📦 Kopiko Blanca (Box of 30)              ₱ 360.00   |
|     Stock: 4 boxes | Cost: ₱300.00                    |
|     [ ✂️ UNPACK TINGI ]                               |
|                                                       |
|  ☕ Kopiko Blanca Sachet (Tingi Unit)       ₱  14.00   |
|     Stock: 18 pcs  | Cost: ₱10.00                     |
|     Linked to: Box of 30                              |
|                                                       |
|  🥫 555 Sardines in Tomato Sauce 155g      ₱  24.00   |
|     Stock: 2 pcs [⚠️ LOW STOCK]                        |
|     Cost: ₱20.00   | Exp: 2026-11-30                  |
+-------------------------------------------------------+
|  [ UNPACK TINGI MODAL ]                               |
|  Bulk Item:   Kopiko Blanca (Box of 30)               |
|  Target Unit: Kopiko Blanca Sachet (1 box = 30 pcs)   |
|  Quantity to Unpack:  [-]  1  [+]                     |
|  Preview: -1 Box (4->3) | +30 Sachets (18->48 pcs)    |
|  [ Cancel ]                  [ Confirm Unpack ]       |
+-------------------------------------------------------+
```

* **How to Draw in Figma/Canva:**
  1. Filter Chips: Horizontal scrolling chips at top.
  2. Inventory Cards: White cards with subtle shadow, showing title, stock count, and retail price.
  3. Tingi Button: Amber outlined action button with scissors icon: `[ ✂️ UNPACK TINGI ]`.

---

#### Screen 4: Customer Credit Ledger (`CustomersScreen` & `CustomerLedgerScreen`)
```
+-------------------------------------------------------+
|  Customer Credit (Utang)               [+ New Customer]|
|  +-------------------------------------------------+  |
|  | TOTAL STORE RECEIVABLES:   ₱ 4,820.00           |  |
|  | 14 Active Accounts with Balances                |  |
|  +-------------------------------------------------+  |
|  [ 🔍 Search customer name or phone...             ]  |
+-------------------------------------------------------+
|  SUKI DIRECTORY                                       |
|                                                       |
|  👤 Aling Nena Santos              Utang: ₱ 450.00    |
|     0917-555-0192 | Last: 2 days ago        [View >]  |
|                                                       |
|  👤 Mang Kanor Reyes               Utang: ₱ 1,200.00  |
|     0922-444-1234 | Last: Today             [View >]  |
+-------------------------------------------------------+
|  CUSTOMER LEDGER: Aling Nena Santos                   |
|  Current Balance: ₱ 450.00                            |
|                                                       |
|  HISTORY:                                             |
|  • 2026-10-24 | CHARGE (POS Sale)          + ₱ 115.00 |
|    Items: Coke 1.5L, Pancit Canton x2                 |
|  • 2026-10-20 | PAYMENT (Cash)             - ₱ 200.00 |
|    Note: "Partial pay on sweldo"                      |
|                                                       |
|  [ 💰 RECORD PAYMENT ]        [ 📞 Call / SMS Customer ]|
+-------------------------------------------------------+
```

* **How to Draw in Figma/Canva:**
  1. Top Banner: Rose/Crimson card (`#FFE4E6`) showing total store credit collectibles in large bold red text.
  2. Customer Cards: Clean rows with customer name, phone number, and bold balance badge on the right.
  3. Ledger Rows: Chronological audit timeline with red `+` badges for charges and green `-` badges for payments.

---

#### Screen 5: Analytical Dashboard & Smart Alerts (`DashboardScreen`)
```
+-------------------------------------------------------+
|  TindaTrack Dashboard                [📅 Today: Oct 26]|
+-------------------------------------------------------+
|  TODAY'S METRICS                                      |
|  +------------------------+  +----------------------+ |
|  | GROSS SALES            |  | ESTIMATED PROFIT     | |
|  | ₱ 3,420.00             |  | ₱ 684.00 (20%)       | |
|  +------------------------+  +----------------------+ |
|  | COMPLETED ORDERS       |  | STORE UTANG TOTAL    | |
|  | 38 Transactions        |  | ₱ 4,820.00           | |
|  +------------------------+  +----------------------+ |
+-------------------------------------------------------+
|  🚨 CRITICAL INVENTORY ALERTS                         |
|  +-------------------------------------------------+  |
|  | ⚠️ 3 Items Low on Stock:                        |  |
|  | • 555 Sardines (2 left)  • Datu Puti Soy (1 left)| |
|  | • Safeguard Pure White (3 left)                 |  |
|  +-------------------------------------------------+  |
|  | ⌛ 2 Items Expiring Soon:                        |  |
|  | • Magnolia Fresh Milk 1L (Expires in 3 days)    |  |
|  | • Gardenia Loaf Bread (Expires Tomorrow)        |  |
|  +-------------------------------------------------+  |
+-------------------------------------------------------+
|  💡 SEASONAL STORE RECOMMENDATIONS                    |
|  +-------------------------------------------------+  |
|  | 🎃 October / Undas & All Saints' Season          |  |
|  | High demand expected for: Candles, Matches,      |  |
|  | Canned Goods, and Instant Coffee.                |  |
|  +-------------------------------------------------+  |
|  [Restock Helper]                       [Sales Report]|
+-------------------------------------------------------+
```

* **How to Draw in Figma/Canva:**
  1. KPI Grid: 2×2 grid of rounded cards displaying Sales (Emerald), Profit (Teal), Orders (Blue), and Utang (Rose).
  2. Alerts Section: Amber border warning box listing low-stock and soon-to-expire merchandise.
  3. Seasonal Advice: Purple card providing cultural retail tips tailored to the Philippine calendar.

---

#### Screen 6: Thermal Monospace Receipt & Void Modal (`ReceiptDialog`)
```
+-------------------------------------------------------+
|                    RECEIPT PREVIEW                    |
+-------------------------------------------------------+
|  ==================================================  |
|                     TINDATRACK STORE                  |
|               Purok 4, Barangay San Jose              |
|                     Tel: 0917-555-0192                |
|  ==================================================  |
|  Date: 2026-10-26 17:01           TxID: TT-98421     |
|  Cashier: Store Owner             Tender: CASH        |
|  --------------------------------------------------  |
|  Item                     Qty     Price      Total    |
|  --------------------------------------------------  |
|  Coca-Cola 1.5L             1     75.00      75.00    |
|  Lucky Me Pancit Canton     2     15.00      30.00    |
|  Ice Candy (Mango) [Quick]  2      5.00      10.00    |
|  --------------------------------------------------  |
|  Subtotal:                                 ₱ 115.00   |
|  Discount (None):                          ₱   0.00   |
|  TOTAL DUE:                                ₱ 115.00   |
|  Cash Tendered:                            ₱ 200.00   |
|  Change:                                   ₱  85.00   |
|  ==================================================  |
|           Salamat sa pagbili sa aming tindahan!       |
|  ==================================================  |
|                                                       |
|  [ 🖨️ Print Receipt ]               [ 📤 Share (SMS/App) ]|
|                                                       |
|  [ ⚠️ VOID THIS TRANSACTION (RESTORE INVENTORY) ]     |
|                                                       |
|                     [ Close Window ]                  |
+-------------------------------------------------------+
```

* **How to Draw in Figma/Canva:**
  1. Receipt Card: Off-white `#FDFBF7` container with dark grey monospace text (`Courier New` or `Roboto Mono`).
  2. Divider: Dashed lines simulating a perforated thermal printer paper cut.
  3. Void Button: Prominent dark red outline button at bottom with warning triangle icon.

---

### 3.4.3 Summary of Screen Interactions & Navigation Map

```mermaid
flowchart TD
    Dashboard["1. DashboardScreen\n(KPIs, Expiry & Stock Alerts)"]
    Inventory["2. InventoryScreen\n(Catalog & Tingi Unpack)"]
    Cashier["3. ScannerScreen\n(Camera Barcode & Cart)"]
    SalesHistory["4. SalesHistoryScreen\n(Past Transactions & Receipts)"]
    Customers["5. CustomersScreen\n(Utang Directory & Ledgers)"]

    %% Modals and Sub-screens
    Checkout["CheckoutSheet\n(Tender Cash / Utang)"]
    Receipt["ReceiptDialog\n(Print & Void Transaction)"]
    UnpackModal["UnpackTingiDialog\n(Convert Box to Pieces)"]
    LedgerModal["CustomerLedgerScreen\n(Payment & Charge History)"]

    Cashier -->|Tap Checkout| Checkout
    Checkout -->|Confirm Payment| Receipt
    Receipt -->|Void Sale| SalesHistory
    Inventory -->|Tap Unpack| UnpackModal
    Customers -->|Select Customer| LedgerModal
    Dashboard -->|Tap Restock| Inventory
```
