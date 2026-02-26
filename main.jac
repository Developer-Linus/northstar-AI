import from uuid { uuid4 }
import from dotenv { load_dotenv }
import from byllm.lib { Model }
cl import "./styles.css";

glob llm = Model(model_name="claude-sonnet-4-20250514");

# Enum removes ambiguity while AI will be classifying
enum Category {
    WORK,
    PERSONAL,
    SHOPPING,
    HEALTH,
    FITNESS,
    SOCIAL,
    FINANCE,
    OTHER
}

enum Unit { PIECE, LB, OZ, CUP, TBSP, TSP, BUNCH }

obj Ingredient {
    has name: str,
        quantity: float,
        unit: Unit,
        cost: float,
        carby: bool;
}

sem Ingredient.cost = "Estimated cost in USD";
sem Ingredient.carby = "True if this ingredient is high in carbohydrates";

"""Categorize a task based on its title."""
def categorize(title: str) -> Category by llm();

"""Generate a shopping list of ingredients needed for a described meal."""
def generate_shopping_list(meal_description: str) -> list[Ingredient] by llm();

# A node becomes a persistent data container in the graph when attached to a root node
node Todo {
    has id: str,
        title: str,
        done: bool = False,
        category: str = 'other';
}

node ShoppingItem {
    has name: str,
        quantity: float,
        unit: str,
        cost: float,
        carby: bool;
}

"""Add a todo and return it."""
def:pub add_todo(title: str) -> dict {
    category = str(categorize(title)).split(".")[-1].lower();
    todo = root ++> Todo(id=str(uuid4()), title=title, category=category);
    return {
        "id": todo[0].id,
        "title": todo[0].title,
        "done": todo[0].done,
        "category": todo[0].category
    };
}

"""Get all todos."""
def:pub get_todos -> list {
    return [
        {"id": t.id, "title": t.title, "done": t.done, "category": t.category}
        for t in [root-->](?:Todo)
    ];
}

"""Toggle a todo's done status."""
def:pub toggle_todo(id: str) -> dict {
    for todo in [root-->](?:Todo) {
        if todo.id == id {
            todo.done = not todo.done;
            return {
                "id": todo.id,
                "title": todo.title,
                "done": todo.done,
                "category": todo.category
            };
        }
    }
    return {};
}

"""Delete a todo."""
def:pub delete_todo(id: str) -> dict {
    for todo in [root-->](?:Todo) {
        if todo.id == id {
            del todo;
            return {"deleted": id};
        }
    }
    return {};
}

'''Generate a shopping meal from a meal description'''
def:pub generate_shopping(meal: str) -> list {
    # Clear old items
    for item in [root-->](?:ShoppingItem) {
        del item;
    }
    # Generate new ones
    ingredients = generate_shopping_list(meal);
    result: list = [];
    for ing in ingredients {
        data = {
            "name": ing.name,
            "quantity": ing.quantity,
            "unit": str(ing.unit).split(".")[-1].lower(),
            "cost": ing.cost,
            "carby": ing.carby
        };
        root ++> ShoppingItem(
            name=data["name"],
            quantity=data["quantity"],
            unit=data["unit"],
            cost=data["cost"],
            carby=data["carby"]
        );
        result.append(data);
    }
    return result;
}

'''Get the current shopping list'''
def:pub get_shopping_list -> list {
    return [
        {
            "name": item.name,
            "quantity": item.quantity,
            "unit": item.unit,
            "cost": item.cost,
            "carby": item.carby
        } for item in [root-->](?:ShoppingItem)
    ];
}

'''Clear shopping list'''
def:pub clear_shopping_list -> dict {
    for item in [root-->](?:ShoppingItem) {
        del item;
    }
    return {"cleared": True};
}

cl def:pub app -> JsxElement {
    has tasks: list = [],
        task_text: str = "",
        meal_text: str = "",
        ingredients: list = [],
        generating: bool = False;

    async can with entry {
        tasks = await get_todos();
        ingredients = await get_shopping_list();
    }

    async def add -> None {
        if task_text.strip() {
            todo = await add_todo(task_text.strip());
            items = tasks.concat([todo]);
            text = "";
        }
    }

    async def toggle(id: str) -> None {
        await toggle_todo(id);
        tasks = tasks.map(
            lambda t: any  -> any { return {
                "id": t.id,
                "title": t.title,
                "done": not t.done,
                "category": t.category
            }
            if t.id == id
            else t; }
        );
    }

    async def remove(id: str) -> None {
        await delete_todo(id);
        items = tasks.filter(lambda t: any  -> bool { return t.id != id; });
    }

    async def generate_meal_list -> None {
        if meal_text.strip() {
            generating = True;
            ingredients = await generate_shopping(meal_text.strip());
            generating = False;
        }
    }

    async def clear_list -> None {
        await clear_shopping_list();
        ingredients = [];
        meal_text = "";
    }

    remaining = len(tasks.filter(lambda t: any  -> bool { return not t.done; }));
    total_cost = 0.0;
    for ing in ingredients {
        total_cost += ing.cost;
    }

    return
        <div class="container">
            <h1>
                AI Day Planner
            </h1>
            <div class="two-column">
                <div class="column">
                    <h2>
                        Today's Tasks
                    </h2>
                    <div class="input-row">
                        <input
                            class="input"
                            value={task_text}
                            onChange={lambda e: any  -> None { task_text = e.target.value;}}
                            onKeyPress={lambda e: any  -> None { if e.key == "Enter" {
                                add();
                            }}}
                            placeholder="What needs to be done today?"
                        />
                        <button class="btn-add" onClick={add}>
                            Add
                        </button>
                    </div>
                    {[
                        <div key={t.id} class="task-item">
                            <input
                                type="checkbox"
                                checked={t.done}
                                onChange={lambda -> None { toggle(t.id);}}
                            />
                            <span
                                class={"task-title " + ("task-done" if t.done else "")}
                            >
                                {t.title}
                            </span>
                            {(
                                <span class="category">
                                    {t.category}
                                </span>
                            )
                            if t.category and t.category != "other"
                            else None}
                            <button
                                class="btn-delete"
                                onClick={lambda -> None { remove(t.id);}}
                            >
                                X
                            </button>
                        </div> for t in tasks
                    ]}
                    <div class="count">
                        {remaining} tasks remaining
                    </div>
                </div>
                <div class="column">
                    <h2>
                        Meal Shopping List
                    </h2>
                    <div class="input-row">
                        <input
                            class="input"
                            value={meal_text}
                            onChange={lambda e: any  -> None { meal_text = e.target.value;}}
                            onKeyPress={lambda e: any  -> None { if e.key == "Enter" {
                                generate_meal_list();
                            }}}
                            placeholder="Describe a meal, e.g. 'chicken stir fry for 4'"
                        />
                        <button
                            class="btn-generate"
                            onClick={generate_meal_list}
                            disabled={generating}
                        >
                            {("Generating..." if generating else "Generate")}
                        </button>
                    </div>
                    {(
                        <div class="generating-msg">
                            Generating with AI...
                        </div>
                    )
                    if generating
                    else None}
                    {[
                        <div key={ing.name} class="ingredient-item">
                            <div class="ing-info">
                                <span class="ing-name">
                                    {ing.name}
                                </span>
                                <span class="ing-qty">
                                    {ing.quantity}{ing.unit}
                                </span>
                            </div>
                            <div class="ing-meta">
                                {(
                                    <span class="carb-badge">
                                        Carbs
                                    </span>
                                )
                                if ing.carby
                                else None}
                                <span class="ing-cost">
                                    ${ing.cost.toFixed(2)}
                                </span>
                            </div>
                        </div> for ing in ingredients
                    ]}
                    {(
                        <div class="shopping-footer">
                            <span class="total">
                                Total: ${total_cost.toFixed(2)}
                            </span>
                            <button class="btn-clear" onClick={clear_list}>
                                Clear
                            </button>
                        </div>
                    )
                    if len(ingredients) > 0
                    else None}
                </div>
            </div>
        </div>;
}

with entry {
    load_dotenv();
}
