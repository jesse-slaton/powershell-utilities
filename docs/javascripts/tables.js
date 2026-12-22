// Progressive enhancement for the generated reference overview tables (issue #321).
//
// A table opts in with a data-filter-column attribute on one of its header cells. The reference
// generator writes that marker through the attr_list Markdown extension, so the header cell
// renders as <th data-filter-column="Category">. With JavaScript off, or when the marker is
// absent, every table stays complete and in its generated (category-then-name) order.
//
// The same file is meant to work on the Material-for-MkDocs sites in the sibling repositories:
// both themes expose document$, and the DOM-ready fallback covers a page without that hook.
(function () {
    'use strict';

    // Visible text of one cell (link text, not the URL), trimmed.
    function cellText(row, index) {
        var cell = row.cells[index];
        return cell ? cell.textContent.trim() : '';
    }

    // All of a row's visible text, for the free-text filter.
    function rowText(row) {
        return Array.prototype.map.call(row.cells, function (cell) {
            return cell.textContent.trim();
        }).join(' ');
    }

    // Case-insensitive comparison that keeps ties in their current (stable) order.
    function compare(a, b) {
        var x = a.toLowerCase();
        var y = b.toLowerCase();
        if (x < y) { return -1; }
        if (x > y) { return 1; }
        return 0;
    }

    // Distinct values of the filter column, in first-seen order (which is the generated order).
    function distinctValues(rows, index) {
        var values = [];
        rows.forEach(function (row) {
            var value = cellText(row, index);
            if (values.indexOf(value) === -1) { values.push(value); }
        });
        return values;
    }

    function enhanceAll() {
        document.querySelectorAll('table th[data-filter-column]').forEach(enhance);
    }

    function enhance(filterHeader) {
        if (filterHeader.dataset.tablesEnhanced) { return; }
        var table = filterHeader.closest('table');
        if (!table || !table.tHead || !table.tBodies.length) { return; }
        filterHeader.dataset.tablesEnhanced = '1';
        // A data attribute, not a class: the theme styles classless tables and a class would
        // remove its cell padding, alignment and borders.
        table.dataset.sortableTable = '1';

        var headerCells = Array.prototype.slice.call(table.tHead.rows[0].cells)
            .filter(function (cell) { return cell.tagName === 'TH'; });
        var filterIndex = headerCells.indexOf(filterHeader);
        if (filterIndex < 0) { return; }
        var headerNames = headerCells.map(function (cell) { return cell.textContent.trim(); });
        var columnName = filterHeader.dataset.filterColumn || headerNames[filterIndex];
        var body = table.tBodies[0];
        var rows = Array.prototype.slice.call(body.rows);
        var values = distinctValues(rows, filterIndex);

        // sort keys: up to two entries { col, dir } (dir 1 ascending, -1 descending). keys[0] is
        // the primary key, keys[1] the shift-clicked secondary key.
        var state = { keys: [], text: '', checked: values.slice() };

        var controls = buildControls(columnName, values);
        table.parentNode.insertBefore(controls, table);

        headerCells.forEach(function (th, index) {
            var button = document.createElement('button');
            button.type = 'button';
            button.className = 'sortable-header';
            button.textContent = th.textContent;
            th.textContent = '';
            th.appendChild(button);
            button.addEventListener('click', function (event) { sort(index, event.shiftKey); });
        });

        function describeSort(index) {
            var name = headerNames[index];
            var primary = state.keys[0];
            var secondary = state.keys[1];
            if (primary && primary.col === index) {
                return 'Sort by ' + name + ', ' + (primary.dir === 1 ? 'ascending' : 'descending');
            }
            if (secondary && secondary.col === index) {
                return 'Sort by ' + name + ', secondary ' + (secondary.dir === 1 ? 'ascending' : 'descending');
            }
            return 'Sort by ' + name;
        }

        function sort(index, shift) {
            var primary = state.keys[0];
            if (shift) {
                // Shift-click keeps the primary key and adds or cycles the secondary key.
                if (!primary) {
                    state.keys = [{ col: index, dir: 1 }];
                } else if (primary.col !== index) {
                    var secondary = state.keys[1];
                    if (secondary && secondary.col === index) {
                        if (secondary.dir === 1) { secondary.dir = -1; } else { state.keys = [primary]; }
                    } else {
                        state.keys = [primary, { col: index, dir: 1 }];
                    }
                }
            } else {
                // Plain click: one key, cycling ascending, descending, then back to the original order.
                if (primary && primary.col === index) {
                    if (primary.dir === 1) { state.keys = [{ col: index, dir: -1 }]; } else { state.keys = []; }
                } else {
                    state.keys = [{ col: index, dir: 1 }];
                }
            }
            applySort();
        }

        function applySort() {
            var order = rows.slice();
            if (state.keys.length) {
                order.sort(function (a, b) {
                    for (var i = 0; i < state.keys.length; i++) {
                        var key = state.keys[i];
                        var result = compare(cellText(a, key.col), cellText(b, key.col));
                        if (result !== 0) { return result * key.dir; }
                    }
                    return 0;
                });
            }
            order.forEach(function (row) { body.appendChild(row); });
            var primary = state.keys[0];
            var secondary = state.keys[1];
            headerCells.forEach(function (th, index) {
                var dataSort = '';
                if (primary && primary.col === index) { dataSort = primary.dir === 1 ? 'asc' : 'desc'; }
                else if (secondary && secondary.col === index) { dataSort = secondary.dir === 1 ? 'secondary-asc' : 'secondary-desc'; }
                if (dataSort) { th.setAttribute('data-sort', dataSort); } else { th.removeAttribute('data-sort'); }
                if (primary && primary.col === index) {
                    th.setAttribute('aria-sort', primary.dir === 1 ? 'ascending' : 'descending');
                } else {
                    th.removeAttribute('aria-sort');
                }
                var button = th.querySelector('button');
                if (button) { button.setAttribute('aria-label', describeSort(index)); }
            });
        }

        function applyFilters() {
            var text = state.text.trim().toLowerCase();
            var visible = 0;
            rows.forEach(function (row) {
                var matchesText = rowText(row).toLowerCase().indexOf(text) !== -1;
                var matchesCheck = state.checked.indexOf(cellText(row, filterIndex)) !== -1;
                var show = matchesText && matchesCheck;
                row.hidden = !show;
                if (show) { visible += 1; }
            });
            controls.setCount(visible, rows.length);
        }

        function reset() {
            state.keys = [];
            state.text = '';
            state.checked = values.slice();
            controls.clear();
            applySort();
            applyFilters();
        }

        controls.onSearch = function (value) { state.text = value; applyFilters(); };
        controls.onCheckbox = function (value, checked) {
            if (checked) {
                if (state.checked.indexOf(value) === -1) { state.checked.push(value); }
            } else {
                state.checked = state.checked.filter(function (v) { return v !== value; });
            }
            applyFilters();
        };
        controls.onReset = reset;

        applySort();
        applyFilters();
    }

    function buildControls(columnName, values) {
        var container = document.createElement('div');
        container.className = 'sortable-table-controls';

        var searchLabel = document.createElement('label');
        searchLabel.className = 'sortable-search';
        searchLabel.appendChild(document.createTextNode('Search '));
        var search = document.createElement('input');
        search.type = 'search';
        search.placeholder = 'Filter by any column';
        search.addEventListener('input', function () { container.onSearch(search.value); });
        searchLabel.appendChild(search);
        container.appendChild(searchLabel);

        var fieldset = document.createElement('fieldset');
        fieldset.className = 'sortable-checkboxes';
        var legend = document.createElement('legend');
        legend.textContent = columnName;
        fieldset.appendChild(legend);
        var boxes = [];
        values.forEach(function (value) {
            var label = document.createElement('label');
            var checkbox = document.createElement('input');
            checkbox.type = 'checkbox';
            checkbox.value = value;
            checkbox.checked = true;
            checkbox.addEventListener('change', function () { container.onCheckbox(value, checkbox.checked); });
            label.appendChild(checkbox);
            label.appendChild(document.createTextNode(' ' + value));
            fieldset.appendChild(label);
            boxes.push(checkbox);
        });
        container.appendChild(fieldset);

        var reset = document.createElement('button');
        reset.type = 'button';
        reset.className = 'sortable-reset';
        reset.textContent = 'Reset';
        reset.addEventListener('click', function () { container.onReset(); });
        container.appendChild(reset);

        var count = document.createElement('div');
        count.className = 'sortable-count';
        count.setAttribute('aria-live', 'polite');
        container.appendChild(count);

        container.setCount = function (shown, total) {
            count.textContent = shown + ' of ' + total + ' shown';
        };
        container.clear = function () {
            search.value = '';
            boxes.forEach(function (box) { box.checked = true; });
        };

        return container;
    }

    // Run at readiness even when document$ exists, in case the theme does not replay the initial
    // document on subscribe; the data-tablesEnhanced marker above makes a second call a no-op.
    // Zensical re-renders the body on instant navigation, so also subscribe to document$ when present.
    function boot() { enhanceAll(); }
    if (typeof document$ !== 'undefined' && typeof document$.subscribe === 'function') {
        document$.subscribe(boot);
    }
    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', boot);
    } else {
        boot();
    }
})();
