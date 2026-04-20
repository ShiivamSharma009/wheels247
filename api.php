<?php
require_once 'config.php';

$action = $_GET['action'] ?? $_POST['action'] ?? '';
$db     = getDB();

switch ($action) {

    case 'dashboard':
        $stats = [];
        $stats['total_cars']      = $db->query("SELECT COUNT(*) c FROM Cars")->fetch_assoc()['c'];
        $stats['total_customers'] = $db->query("SELECT COUNT(*) c FROM Customers")->fetch_assoc()['c'];
        $stats['total_sales']     = $db->query("SELECT COUNT(*) c FROM Sales")->fetch_assoc()['c'];
        $stats['total_revenue']   = $db->query("SELECT COALESCE(SUM(amount),0) c FROM Sales")->fetch_assoc()['c'];
        $stats['low_stock']       = $db->query("SELECT COUNT(*) c FROM Cars WHERE stock_qty <= 2 AND stock_qty > 0")->fetch_assoc()['c'];
        $stats['out_of_stock']    = $db->query("SELECT COUNT(*) c FROM Cars WHERE stock_qty = 0")->fetch_assoc()['c'];
        $monthly = [];
        $res = $db->query("SELECT month, total_sales, total_revenue FROM vw_monthly_sales LIMIT 6");
        while ($row = $res->fetch_assoc()) $monthly[] = $row;
        $stats['monthly'] = array_reverse($monthly);
        $top_cars = [];
        $res = $db->query("SELECT c.brand, c.model, COUNT(*) sold FROM Sales s INNER JOIN Cars c ON s.car_id=c.car_id GROUP BY s.car_id ORDER BY sold DESC LIMIT 5");
        while ($row = $res->fetch_assoc()) $top_cars[] = $row;
        $stats['top_cars'] = $top_cars;
        echo json_encode($stats);
        break;

    case 'get_cars':
        $search = $db->real_escape_string($_GET['search'] ?? '');
        $where  = $search ? "WHERE brand LIKE '%$search%' OR model LIKE '%$search%'" : '';
        $rows   = [];
        $res    = $db->query("SELECT * FROM vw_inventory $where");
        while ($row = $res->fetch_assoc()) $rows[] = $row;
        echo json_encode($rows);
        break;

    case 'add_car':
        $d = json_decode(file_get_contents('php://input'), true);
        $stmt = $db->prepare("INSERT INTO Cars (brand,model,year,color,fuel_type,price,stock_qty) VALUES (?,?,?,?,?,?,?)");
        $stmt->bind_param('ssissdi', $d['brand'],$d['model'],$d['year'],$d['color'],$d['fuel_type'],$d['price'],$d['stock_qty']);
        echo json_encode($stmt->execute() ? ['success'=>true] : ['error'=>$stmt->error]);
        break;

    case 'update_stock':
        $d = json_decode(file_get_contents('php://input'), true);
        $stmt = $db->prepare("UPDATE Cars SET stock_qty=? WHERE car_id=?");
        $stmt->bind_param('ii', $d['stock_qty'], $d['car_id']);
        echo json_encode($stmt->execute() ? ['success'=>true] : ['error'=>$stmt->error]);
        break;

    case 'delete_car':
        $d    = json_decode(file_get_contents('php://input'), true);
        $stmt = $db->prepare("DELETE FROM Cars WHERE car_id=?");
        $stmt->bind_param('i', $d['car_id']);
        echo json_encode($stmt->execute() ? ['success'=>true] : ['error'=>$stmt->error]);
        break;

    case 'get_customers':
        $rows = [];
        $res  = $db->query("SELECT * FROM Customers ORDER BY name");
        while ($row = $res->fetch_assoc()) $rows[] = $row;
        echo json_encode($rows);
        break;

    case 'get_leads':
        $rows = [];
        $res  = $db->query("SELECT * FROM vw_leads");
        while ($row = $res->fetch_assoc()) $rows[] = $row;
        echo json_encode($rows);
        break;

    case 'add_customer':
        $d = json_decode(file_get_contents('php://input'), true);
        $stmt = $db->prepare("CALL sp_register_customer(?,?,?,?,?)");
        $stmt->bind_param('sssss', $d['name'],$d['phone'],$d['email'],$d['address'],$d['dob']);
        echo json_encode($stmt->execute() ? ['success'=>true] : ['error'=>$stmt->error]);
        break;

    case 'delete_customer':
        $d    = json_decode(file_get_contents('php://input'), true);
        $stmt = $db->prepare("DELETE FROM Customers WHERE customer_id=?");
        $stmt->bind_param('i', $d['customer_id']);
        echo json_encode($stmt->execute() ? ['success'=>true] : ['error'=>$stmt->error]);
        break;

    case 'get_employees':
        $rows = [];
        $res  = $db->query("SELECT * FROM Employees ORDER BY name");
        while ($row = $res->fetch_assoc()) $rows[] = $row;
        echo json_encode($rows);
        break;

    case 'get_top_employees':
        $rows = [];
        $res  = $db->query("SELECT * FROM vw_top_employees");
        while ($row = $res->fetch_assoc()) $rows[] = $row;
        echo json_encode($rows);
        break;

    case 'add_employee':
        $d = json_decode(file_get_contents('php://input'), true);
        $stmt = $db->prepare("INSERT INTO Employees (name,role,salary,hire_date,phone) VALUES (?,?,?,?,?)");
        $stmt->bind_param('ssdss', $d['name'],$d['role'],$d['salary'],$d['hire_date'],$d['phone']);
        echo json_encode($stmt->execute() ? ['success'=>true] : ['error'=>$stmt->error]);
        break;

    case 'delete_employee':
        $d    = json_decode(file_get_contents('php://input'), true);
        $stmt = $db->prepare("DELETE FROM Employees WHERE emp_id=?");
        $stmt->bind_param('i', $d['emp_id']);
        echo json_encode($stmt->execute() ? ['success'=>true] : ['error'=>$stmt->error]);
        break;

    case 'get_sales':
        $rows = [];
        $res  = $db->query("SELECT * FROM vw_sales_detail ORDER BY sale_date DESC");
        while ($row = $res->fetch_assoc()) $rows[] = $row;
        echo json_encode($rows);
        break;

    case 'get_monthly_sales':
        $rows = [];
        $res  = $db->query("SELECT * FROM vw_monthly_sales");
        while ($row = $res->fetch_assoc()) $rows[] = $row;
        echo json_encode($rows);
        break;

    case 'add_sale':
        $d    = json_decode(file_get_contents('php://input'), true);
        $stmt = $db->prepare("CALL sp_add_sale(?,?,?,?,?)");
        $stmt->bind_param('iiids', $d['car_id'],$d['customer_id'],$d['emp_id'],$d['amount'],$d['payment_mode']);
        if ($stmt->execute()) {
            echo json_encode(['success'=>true, 'acid_note'=>'Transaction committed successfully.']);
        } else {
            echo json_encode(['error'=>$stmt->error, 'acid_note'=>'Transaction rolled back.']);
        }
        break;

    case 'get_test_drives':
        $rows = [];
        $res  = $db->query("
            SELECT td.td_id, td.td_date,
                   CONCAT(c.brand,' ',c.model) AS car,
                   cu.name AS customer, e.name AS employee, td.feedback
            FROM Test_Drives td
            INNER JOIN Cars c       ON td.car_id      = c.car_id
            INNER JOIN Customers cu ON td.customer_id = cu.customer_id
            INNER JOIN Employees e  ON td.emp_id      = e.emp_id
            ORDER BY td.td_date DESC");
        while ($row = $res->fetch_assoc()) $rows[] = $row;
        echo json_encode($rows);
        break;

    case 'add_test_drive':
        $d    = json_decode(file_get_contents('php://input'), true);
        $stmt = $db->prepare("INSERT INTO Test_Drives (car_id,customer_id,emp_id,td_date,feedback) VALUES (?,?,?,?,?)");
        $stmt->bind_param('iiiss', $d['car_id'],$d['customer_id'],$d['emp_id'],$d['td_date'],$d['feedback']);
        echo json_encode($stmt->execute() ? ['success'=>true] : ['error'=>$stmt->error]);
        break;

    case 'get_services':
        $rows = [];
        $res  = $db->query("
            SELECT sr.service_id, sr.service_date,
                   CONCAT(c.brand,' ',c.model) AS car,
                   cu.name AS customer, sr.description, sr.cost
            FROM Service_Records sr
            INNER JOIN Cars c       ON sr.car_id      = c.car_id
            INNER JOIN Customers cu ON sr.customer_id = cu.customer_id
            ORDER BY sr.service_date DESC");
        while ($row = $res->fetch_assoc()) $rows[] = $row;
        echo json_encode($rows);
        break;

    case 'add_service':
        $d    = json_decode(file_get_contents('php://input'), true);
        $stmt = $db->prepare("INSERT INTO Service_Records (car_id,customer_id,service_date,description,cost) VALUES (?,?,?,?,?)");
        $stmt->bind_param('iissd', $d['car_id'],$d['customer_id'],$d['service_date'],$d['description'],$d['cost']);
        echo json_encode($stmt->execute() ? ['success'=>true] : ['error'=>$stmt->error]);
        break;

    case 'get_stock_log':
        $rows = [];
        $res  = $db->query("
            SELECT sl.log_id, sl.logged_at,
                   CONCAT(c.brand,' ',c.model) AS car,
                   sl.change_type, sl.qty_change
            FROM Stock_Log sl
            INNER JOIN Cars c ON sl.car_id=c.car_id
            ORDER BY sl.logged_at DESC");
        while ($row = $res->fetch_assoc()) $rows[] = $row;
        echo json_encode($rows);
        break;

    case 'run_sql':
        $input = file_get_contents('php://input');
        $d     = json_decode($input, true);
        $query = trim($d['query'] ?? '');
        if (!$query) {
            echo json_encode(['error' => 'Empty query']);
            break;
        }
        $upper    = strtoupper(ltrim($query));
        $is_write = (bool) preg_match('/^(INSERT|UPDATE|DELETE|CREATE|DROP|ALTER|TRUNCATE|CALL)/', $upper);
        if ($is_write) {
            $db->begin_transaction();
            try {
                $db->query($query);
                if ($db->error) throw new Exception($db->error);
                $db->commit();
                echo json_encode([
                    'success'   => true,
                    'affected'  => $db->affected_rows,
                    'acid_note' => 'Transaction committed successfully.',
                    'type'      => 'write'
                ]);
            } catch (Exception $e) {
                $db->rollback();
                echo json_encode([
                    'error'     => $e->getMessage(),
                    'acid_note' => 'Transaction rolled back. No changes made.',
                    'type'      => 'write'
                ]);
            }
        } else {
            $res = $db->query($query);
            if ($res === false) {
                echo json_encode(['error' => $db->error]);
            } else {
                $rows  = [];
                $cols  = [];
                if ($res && $res->field_count > 0) {
                    foreach ($res->fetch_fields() as $f) $cols[] = $f->name;
                    while ($row = $res->fetch_assoc()) $rows[] = array_values($row);
                }
                echo json_encode([
                    'columns' => $cols,
                    'rows'    => $rows,
                    'type'    => 'select'
                ]);
            }
        }
        break;

    default:
        echo json_encode(['error' => 'Unknown action: ' . $action]);
}
$db->close();
?>
