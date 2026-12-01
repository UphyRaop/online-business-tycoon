extends RefCounted
## Phase 5.1 employee foundation. Pure state operations; no gameplay or payroll side effects.
## Money values are integer minor units in the company's existing currency.
const SCHEMA_VERSION := 1
const DEPARTMENTS := ["operations", "customer_service", "logistics", "marketing", "finance", "hr", "procurement", "store_management"]
const ROLES := ["operations_executive", "customer_service_officer", "logistics_coordinator", "marketing_specialist", "finance_executive", "hr_executive", "procurement_officer", "store_manager", "department_manager"]

static func defaults() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"next_employee_id": 1,
		"employees": [],
		"applicants": [],
		"departments": [],
		"policies": {},
		"payroll_ledger": [],
		"audit_log": [],
		"workload_carryover": {}
	}

static func upgrade(state: Dictionary) -> void:
	if not state.has("staff") or not state.staff is Dictionary:
		state["staff"] = defaults()
		return
	var staff: Dictionary = state.staff
	for key in defaults():
		if not staff.has(key) or typeof(staff[key]) != typeof(defaults()[key]):
			staff[key] = defaults()[key].duplicate(true) if defaults()[key] is Array or defaults()[key] is Dictionary else defaults()[key]
	staff["schema_version"] = SCHEMA_VERSION
	var largest := 0
	for employee in staff.employees:
		if employee is Dictionary:
			largest = maxi(largest, int(employee.get("id", 0)))
	staff["next_employee_id"] = maxi(int(staff.next_employee_id), largest + 1)

static func candidate(candidate_id: int, display_name: String, role: String, skill: int, salary_minor: int, experience_days: int = 0, reliability: int = 70) -> Dictionary:
	if candidate_id <= 0 or display_name.strip_edges().is_empty() or role not in ROLES or skill < 1 or skill > 100 or salary_minor < 0 or experience_days < 0 or reliability < 0 or reliability > 100:
		return {}
	return {"candidate_id": candidate_id, "name": display_name.strip_edges(), "role": role, "skill": skill, "salary_minor": salary_minor, "experience_days": experience_days, "reliability": reliability}

static func hire(state: Dictionary, applicant: Dictionary, department: String, store_id: String = "", manager_id: int = 0) -> Dictionary:
	upgrade(state)
	if department not in DEPARTMENTS or not applicant is Dictionary or manager_id < 0:
		return {"ok": false, "reason": "invalid_assignment"}
	if applicant.get("role", "") not in ROLES or str(applicant.get("name", "")).strip_edges().is_empty() or int(applicant.get("skill", 0)) < 1 or int(applicant.get("skill", 0)) > 100 or int(applicant.get("salary_minor", -1)) < 0:
		return {"ok": false, "reason": "invalid_applicant"}
	var staff: Dictionary = state.staff
	var applicant_id := int(applicant.get("candidate_id", 0))
	if applicant_id <= 0:
		return {"ok": false, "reason": "invalid_applicant"}
	var applicant_index := -1
	for i in range(staff.applicants.size()):
		if staff.applicants[i] is Dictionary and int(staff.applicants[i].get("candidate_id", 0)) == applicant_id:
			applicant_index = i
			break
	if applicant_index == -1:
		return {"ok": false, "reason": "applicant_not_available"}
	if manager_id != 0:
		var manager_found := false
		for employee in staff.employees:
			if employee is Dictionary and int(employee.get("id", 0)) == manager_id and employee.get("status", "") == "active":
				manager_found = true
		if not manager_found:
			return {"ok": false, "reason": "manager_not_found"}
	var id := int(staff.next_employee_id)
	var employee := {
		"id": id, "name": str(applicant.name), "role": str(applicant.role),
		"department": department, "store_id": store_id, "manager_id": manager_id,
		"status": "active", "hired_day": int(state.get("day", 1)),
		"skill": int(applicant.skill), "reliability": int(applicant.get("reliability", 70)),
		"experience_days": int(applicant.get("experience_days", 0)),
		"salary_minor": int(applicant.salary_minor), "morale": 80, "fatigue": 0,
		"training": [], "capacity_carryover": 0.0
	}
	staff.employees.append(employee)
	staff.next_employee_id = id + 1
	staff.applicants.remove_at(applicant_index)
	staff.audit_log.append({"day": int(state.get("day", 1)), "action": "hire", "employee_id": id})
	return {"ok": true, "employee_id": id}

static func onboarding_multiplier(employee: Dictionary, current_day: int) -> float:
	var elapsed := maxi(0, current_day - int(employee.get("hired_day", current_day)))
	return 0.70 + 0.30 * float(mini(elapsed, 7)) / 7.0
